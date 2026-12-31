import "string_partial_fail"

-- Basic
-- ==
-- input { "Portable Network Graphics" }
-- output { "PNG" }

-- Hyphen in the last word
-- ==
-- input { "Portable Network-Graphics" }
-- output { "PNG" }

-- Lowercase words
-- ==
-- input { "Complementary metal oxide semiconductor" }
-- output { "CMOS" }

-- Lowercase words with a hyphen
-- ==
-- input { "Complementary metal-oxide semiconductor" }
-- output { "CMOS" }

-- Empty phrase
-- ==
-- input { "" }
-- output { "" }

-- Quoted word
-- ==
-- input { "The \"Road\" Not Taken" }
-- output { "TRNT" }

def main (phrase: []u8): []u8 =
  abbreviate phrase
