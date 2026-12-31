import "concept_exercise_string_fail"

-- TASK: 1
-- Expected oven time in minutes
-- ==
-- entry: test_expected_minutes_in_oven
-- input {}
-- output { 40 }

-- TASK: 2
-- Remaining minutes after 25 minutes
-- ==
-- entry: test_remaining_minutes_in_oven
-- input { 25 }
-- output { 15 }

-- Remaining minutes when just put in the oven
-- ==
-- entry: test_remaining_minutes_in_oven
-- input { 0 }
-- output { 40 }

-- TASK: 3
-- Preparation time for one layer
-- ==
-- entry: test_preparation_time_in_minutes
-- input { 1 }
-- output { 2 }

-- Preparation time for four layers
-- ==
-- entry: test_preparation_time_in_minutes
-- input { 4 }
-- output { 8 }

-- TASK: 4
-- Greeting for the cook
-- ==
-- entry: test_greeting
-- input { "Lucian" }
-- output { "Buon appetito, Lucian!" }

entry test_expected_minutes_in_oven: i32 =
  expected_minutes_in_oven

entry test_remaining_minutes_in_oven (actual_minutes_in_oven: i32): i32 =
  remaining_minutes_in_oven actual_minutes_in_oven

entry test_preparation_time_in_minutes (number_of_layers: i32): i32 =
  preparation_time_in_minutes number_of_layers

entry test_greeting (name: []u8): []u8 =
  greeting name
