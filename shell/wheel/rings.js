.pragma library

// Split items into one or two rings, as karabiner-config's Model.rings does.
function rings(items) {
  const isGroup = i => !!i.group;
  const isDigit = i => i.key.length === 1 && i.key >= "0" && i.key <= "9";
  if (items.length <= 10) return [items];
  // A dozen keys of one grid stay one ring: twelve slim wedges read better
  // than a second ring of two.
  if (items.length <= 12 && !items.some(isGroup)) return [items];
  // Sublayers inside, direct commands outside.
  if (items.some(isGroup)) return [items.filter(isGroup), items.filter(i => !isGroup(i))];
  const digits = items.filter(isDigit);
  if (digits.length && digits.length !== items.length
      && Math.max(digits.length, items.length - digits.length) <= 14)
    return [digits, items.filter(i => !isDigit(i))];
  const half = Math.ceil(items.length / 2);
  return [items.slice(0, half), items.slice(half)];
}
