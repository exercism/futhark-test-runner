import "string_pair_partial_fail"

-- Identical strands
-- ==
-- input { "GGACTGAAATCTG" "GGACTGAAATCTG" }
-- output { 0 }

-- Difference at the end
-- ==
-- input { "GGACTGAAATCTG" "GGACTGAAATCTA" }
-- output { 1 }

-- Difference at the start
-- ==
-- input { "GGACTGAAATCTG" "AGACTGAAATCTG" }
-- output { 1 }

-- Differences at both ends
-- ==
-- input { "GGACTGAAATCTG" "AGACTGAAATCTA" }
-- output { 2 }

-- Empty strands
-- ==
-- input { "" "" }
-- output { 0 }

-- Disallow second strand shorter
-- ==
-- input { "GGACTGAAATCTG" "GGAC" }
-- error: Error*

def main (first: []u8) (second: []u8): i32 =
  distance first second
