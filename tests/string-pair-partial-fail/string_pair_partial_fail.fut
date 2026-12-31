-- Deliberately wrong: the first position is never compared, and strands of
-- different lengths are accepted.
def distance [n] [m] (first: [n]u8) (second: [m]u8): i32 =
  let shortest = i64.min n m
  in i32.sum (map (\i -> i32.bool (i > 0 && first[i] != second[i])) (iota shortest))
