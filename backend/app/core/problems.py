class CommandProblem(Exception):
    def __init__(self, status: int, code: str, *reasons: str):
        self.status = status
        self.code = code
        self.reasons = list(reasons)
        super().__init__(code)
