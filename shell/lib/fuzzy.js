.pragma library

// Subsequence match with bonuses for word starts and runs. 0 means no match.
function score(query, text) {
  if (!query) return 1;
  if (!text) return 0;
  const q = query.toLowerCase(), t = text.toLowerCase();
  let s = 0, run = 0, ti = 0;
  for (let qi = 0; qi < q.length; qi++) {
    const at = t.indexOf(q[qi], ti);
    if (at < 0) return 0;
    run = at === ti ? run + 1 : 1;
    const wordStart = at === 0 || " -_./:".includes(t[at - 1]);
    s += 1 + run * 2 + (wordStart ? 6 : 0) - Math.min(at - ti, 5) * 0.3;
    ti = at + 1;
  }
  if (t.startsWith(q)) s += 10;
  return s - t.length * 0.05;   // shorter wins a tie
}

// items: [{ title, subtitle?, boost?, ... }]. Best first; title matches beat
// subtitle ones; `boost` (e.g. how often it's launched) adds to any match and
// orders the list when the query is empty.
function rank(items, query, limit) {
  const out = [];
  for (const it of items) {
    const s = Math.max(score(query, it.title), score(query, it.subtitle || "") * 0.5);
    if (s > 0 || !query) out.push({ item: it, s: s + (it.boost || 0) });
  }
  out.sort((a, b) => b.s - a.s);
  return out.slice(0, limit).map(r => r.item);
}
