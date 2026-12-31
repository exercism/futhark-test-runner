def is_letter (c: u8): bool =
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')

def upper (c: u8): u8 =
  if c >= 'a' && c <= 'z' then c - 32 else c

-- Deliberately wrong: a word only starts at a letter that follows a space.
def abbreviate [n] (phrase: [n]u8): []u8 =
  let starts = filter (\i -> is_letter phrase[i] && (i == 0 || phrase[i - 1] == ' ')) (iota n)
  in map (\i -> upper phrase[i]) starts
