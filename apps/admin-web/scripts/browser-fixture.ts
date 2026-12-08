const cdp = process.env.WHITE_CLOUD_TEST_CDP_ORIGIN ?? 'http://127.0.0.1:9333';
if (!/^http:\/\/127\.0\.0\.1:\d{2,5}$/.test(cdp)) {
  throw new Error('Browser checks require a loopback CDP origin');
}

interface Message { id?: number; error?: {message: string}; result?: unknown }
interface Evaluation { result?: {value?: unknown}; exceptionDetails?: {text: string; exception?: {description?: string}} }

export class Browser {
  private sequence = 0;
  private readonly pending = new Map<number, { resolve: (value: unknown) => void; reject: (error: Error) => void }>();

  constructor(private readonly socket: WebSocket, private readonly origin: string) {
    socket.addEventListener('message', (event) => {
      const data = JSON.parse(String(event.data)) as Message;
      if (!data.id) return;
      const pending = this.pending.get(data.id);
      if (!pending) return;
      this.pending.delete(data.id);
      if (data.error) pending.reject(new Error(data.error.message));
      else pending.resolve(data.result);
    });
  }

  static async open(origin = 'http://127.0.0.1:3033') {
    const response = await fetch(cdp + '/json/new?about:blank', {method: 'PUT'});
    const {webSocketDebuggerUrl} = await response.json() as {webSocketDebuggerUrl: string};
    const socket = new WebSocket(webSocketDebuggerUrl);
    await new Promise<void>((resolve, reject) => {
      socket.addEventListener('open', () => resolve(), {once: true});
      socket.addEventListener('error', () => reject(new Error('Browser debugger connection failed')), {once: true});
    });
    return new Browser(socket, origin);
  }

  call<T>(method: string, params: Record<string, unknown> = {}): Promise<T> {
    return new Promise((resolve, reject) => {
      const id = ++this.sequence;
      this.pending.set(id, {resolve: (value) => resolve(value as T), reject});
      this.socket.send(JSON.stringify({id, method, params}));
    });
  }

  async eval<T>(expression: string): Promise<T> {
    const output = await this.call<Evaluation>('Runtime.evaluate', {
      expression, awaitPromise: true, returnByValue: true, userGesture: true
    });
    if (output.exceptionDetails) throw new Error(output.exceptionDetails.exception?.description ?? output.exceptionDetails.text);
    return output.result?.value as T;
  }

  async until(expression: string, label: string) {
    for (let count = 0; count < 65; count++) {
      try { if (await this.eval(expression)) return; } catch {}
      await new Promise((resolve) => setTimeout(resolve, 180));
    }
    const last = await this.eval<string>("document.body?.innerText.slice(0, 350)").catch(() => '');
    throw new Error('Browser did not show ' + label + ' · ' + last);
  }

  navigate(path: string) { return this.call('Page.navigate', {url: this.origin + path}); }
  close() { this.socket.close(); }
}
