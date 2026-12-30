import type { ActionForm } from '@/features/operations/api/contract';

function choice(form: ActionForm, action: string, title: string) {
  const field = form.fields.find((f) => f.key === 'action');
  if (!field?.choices?.includes(action)) return;
  return {
    ...form,
    title,
    fixedAction: action,
    fields: form.fields.map((f) => (f.key === 'action' ? { ...f, choices: [action] } : f))
  };
}

export function productActionGroups(forms: ActionForm[]) {
  const issues: ActionForm[] = [];
  const advanced: ActionForm[] = [];
  for (const form of forms) {
    // New combo drafts start in the product list toolbar, outside a product review.
    if (form.path.endsWith('/combo-recipes')) continue;
    if (form.path.endsWith('/approval/{action}')) {
      for (const [action, title] of [
        ['request-correction', 'Request product corrections'],
        ['reject', 'Reject product information']
      ]) {
        const item = choice(form, action, title);
        if (item) issues.push(item);
      }
    } else if (form.path.endsWith('/authenticity/{action}')) {
      for (const [action, title] of [
        ['hold', 'Place product on authenticity hold'],
        ['reject', 'Reject product authenticity']
      ]) {
        const item = choice(form, action, title);
        if (item) issues.push(item);
      }
    } else if (form.path.endsWith('/listings/{version_id}/{action}')) {
      const item = choice(form, 'disable', 'Remove product from customer catalogue');
      if (item) advanced.push(item);
    } else if (form.path.endsWith('/revisions')) {
      advanced.push({ ...form, title: 'Revise product information' });
    } else if (form.path.endsWith('/prices/{version_id}')) {
      advanced.push({ ...form, title: 'Change selling price' });
    } else if (!form.path.endsWith('/media') && !form.path.endsWith('/media/{media_id}/state')) {
      // Preserve future non-routine controls rather than silently removing them.
      advanced.push(form);
    }
  }
  return { issues, advanced };
}
