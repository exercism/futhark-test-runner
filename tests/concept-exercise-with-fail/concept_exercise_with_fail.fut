def expected_minutes_in_oven: i32 = 40

-- Deliberately wrong: the minutes are added.
def remaining_minutes_in_oven (actual_minutes_in_oven: i32): i32 =
  expected_minutes_in_oven + actual_minutes_in_oven

def preparation_time_in_minutes (number_of_layers: i32): i32 =
  2 * number_of_layers

-- Deliberately wrong: the exclamation mark is missing.
def greeting (name: []u8): []u8 =
  "Buon appetito, " ++ name
