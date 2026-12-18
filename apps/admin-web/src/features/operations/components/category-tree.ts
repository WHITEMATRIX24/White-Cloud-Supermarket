export type CategoryNode = { id: string; parent_id: string | null };

export type CategoryBranch<T extends CategoryNode> = {
  record: T;
  children: CategoryBranch<T>[];
  matched: boolean;
};

// Retain ancestors of filtered matches and apply the requested sort within sibling groups.
export function categoryTree<T extends CategoryNode>(
  all: readonly T[],
  matching: readonly T[]
): CategoryBranch<T>[] {
  const lookup = new Map(all.map((record) => [record.id, record]));
  const matches = new Set(matching.map((record) => record.id));
  const included = new Set<string>();
  for (const record of matching) {
    let current: T | undefined = record;
    while (current && !included.has(current.id)) {
      included.add(current.id);
      current = current.parent_id ? lookup.get(current.parent_id) : undefined;
    }
  }
  const ordered = [...matching, ...all.filter((record) => !matches.has(record.id))];
  const branches = new Map<string, CategoryBranch<T>>();
  for (const record of ordered) {
    if (included.has(record.id) && !branches.has(record.id)) {
      branches.set(record.id, { record, children: [], matched: matches.has(record.id) });
    }
  }
  const roots: CategoryBranch<T>[] = [];
  for (const branch of branches.values()) {
    const parent = branch.record.parent_id;
    // The server rejects cycles, but protect the display from malformed data too.
    const seen = new Set([branch.record.id]);
    let cursor = parent;
    let cyclic = false;
    while (cursor && branches.has(cursor)) {
      if (seen.has(cursor)) {
        cyclic = true;
        break;
      }
      seen.add(cursor);
      cursor = branches.get(cursor)!.record.parent_id;
    }
    if (parent && branches.has(parent) && !cyclic) {
      branches.get(parent)!.children.push(branch);
    } else roots.push(branch);
  }
  return roots;
}
