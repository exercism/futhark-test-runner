#!/usr/bin/env bash

# Synopsis:
# Run the test runner on a solution.

# Arguments:
# $1: exercise slug
# $2: path to solution folder
# $3: path to output directory

# Output:
# Writes results.json to the output directory, per
# https://github.com/exercism/docs/blob/main/building/tooling/test-runners/interface.md

# Example:
# ./bin/run.sh two-fer path/to/solution/folder/ path/to/output/directory/

# If any required arguments is missing, print the usage and exit
if [[ -z "$1" || -z "$2" || -z "$3" ]]; then
    echo "usage: ./bin/run.sh exercise-slug path/to/solution/folder/ path/to/output/directory/"
    exit 1
fi

# The features supported by this test runner
features='{"tests": ["results_per_test", "task_ids"]}'

slug="$1"
solution_dir=$(realpath "${2%/}")
output_dir=$(realpath "${3%/}")
results_file="${output_dir}/results.json"

# Create the output directory if it doesn't exist
mkdir -p "${output_dir}"

# Symlink in the external packages
ln -sfn "/opt/test-runner/lib" "${solution_dir}/lib"

# The copy of test.fut that we run.
named_test="exercism_test"

work_dir=$(mktemp -d)

cleanup() {
    rm -rf "${work_dir}"
    rm -f "${solution_dir}/${named_test}.fut" \
        "${solution_dir}/${named_test}.c" \
        "${solution_dir}/${named_test}" \
        "${solution_dir}/${named_test}.fut."*
}
trap cleanup EXIT

# Print, as text, the value that an entry point of the compiled tests returns.
# futhark test compiles the tests as a server, which takes commands on stdin.
# $1: entry point, $2: input values, as written in test.fut
run_entry() {
    local entry="$1" program="${solution_dir}/${named_test}"
    local types=() restore=() inputs=() i
    mapfile -t types < <(printf 'inputs %s\n' "${entry}" | "${program}" | grep -v '^%%%')
    for i in "${!types[@]}"; do
        inputs+=("in${i}")
        restore+=("in${i}" "${types[i]#\*}")
    done
    rm -f "${work_dir}/out"
    futhark dataset -b <<< "$2" > "${work_dir}/in" 2> /dev/null || return 1
    {
        (( ${#types[@]} == 0 )) || printf 'restore %s %s\n' "${work_dir}/in" "${restore[*]}"
        printf 'call %s out %s\n' "${entry}" "${inputs[*]}"
        printf 'store %s out\n' "${work_dir}/out"
    } | timeout 5 "${program}" > "${work_dir}/replies" 2> /dev/null
    if grep -q '^%%% FAILURE' "${work_dir}/replies" || [[ ! -s "${work_dir}/out" ]]; then
        return 1
    fi
    futhark dataset < "${work_dir}/out" 2> /dev/null
}

echo "${slug}: testing..."

# ---------- Extract tests from test.fut and name every dataset ----------
# Each test block: description comment, "-- ==", optional "-- entry:",
# "-- input { ... }" or "-- output { ... }" or "-- error: ...".
# The lines after "-- ==" are reported as the test code.
#
# In a concept exercise, a "-- TASK: N" comment line links the test blocks
# that follow it to task N of the instructions, until the next such line.
#
# futhark test identifies a failing dataset by a label derived from its input
# values, truncated to 50 characters. Many inputs share such a label (any two
# strings with the same first 7 characters), so it cannot tell us which test
# failed. A named dataset is reported by its name instead, so we run a copy of
# test.fut in which the datasets of test block N are named "N.1", "N.2", ...
# Lines are only edited in place, so line numbers are those of test.fut.
parsed_json=$(jq -n --rawfile source "${solution_dir}/test.fut" '
    def test_block:
        {id: .id, name: .comment, test_code: (.code | join("\n"))}
        + (if .task then {task_id: .task} else {} end);

    $source | split("\n") |
    reduce .[] as $line (
        {state: "idle", comment: "", id: 0, n: 0, task: null, code: [],
         tests: [], lines: []};
        (.state != "idle" and ($line | test("^--\\s+input\\s*\\{"))) as $is_input |
        (if $is_input then .n += 1 else . end) |
        "\(.id).\(.n)" as $dataset |
        .lines += [
            if $is_input
            then $line | sub("^--\\s+input"; "-- \"" + $dataset + "\" input")
            else $line end
        ] |
        (if .state != "idle" and ($line | startswith("--"))
         then .code += [$line | sub("^-- ?"; "")] else . end) |
        if .state == "idle" then
            if ($line | startswith("-- ==")) then
                .state = "header" | .id += 1 | .n = 0 | .code = []
            elif ($line | test("^--\\s*TASK:\\s*[0-9]+\\s*$")) then
                .task = ($line | capture("(?<task>[0-9]+)") | .task | tonumber)
            elif ($line | startswith("-- ")) then
                .comment = ($line | ltrimstr("-- "))
            else . end
        elif .state == "header" then
            if $is_input
                or ($line | startswith("-- output"))
                or ($line | startswith("-- error:")) then
                .state = "body"
            else . end
        elif .state == "body" then
            if ($line | startswith("--")) then
                .
            else
                .tests += [test_block]
                | .comment = "" | .state = "idle"
            end
        else . end
    ) | if .state == "body" then
            .tests += [test_block]
        else . end
    | {tests: .tests, text: (.lines | join("\n"))}
')

test_info_json=$(jq '.tests' <<< "${parsed_json}")
jq -rj '.text' <<< "${parsed_json}" > "${solution_dir}/${named_test}.fut"

test_output=$(futhark test "${solution_dir}/${named_test}.fut" 2>&1)
exit_code=$?

test_output=$(sed -e "s#${solution_dir}/\{0,1\}##g" \
    -e "s#${named_test}\.fut#test.fut#g" <<< "${test_output}")

# ---------- Handle results based on exit code ----------
if (( exit_code == 0 )); then
    # All tests passed
    jq -n --argjson features "${features}" --argjson tests "${test_info_json}" '
        {features: $features, status: "pass", tests: [
            $tests[] | del(.id) + {status: "pass"}
        ]}
    ' > "${results_file}"
elif grep -q "^Error at" <<< "${test_output}"; then
    # Compilation error — no per-test results.
    jq -n --argjson features "${features}" --arg message "${test_output}" \
        '{features: $features, status: "error", message: $message[:65535]}' > "${results_file}"
else
    # Test failures — parse output to identify which tests failed.
    # futhark test only prints failing datasets:
    #   Entry point: main; dataset: 3.1:
    #   test.fut.main.0.actual and test.fut.main.0.expected do not match:
    #   Value #0: expected False, got True
    # The dataset name gives the test block it belongs to.

    # futhark test compares a string as an array of bytes: it reports that the
    # lengths differ, or the first byte that differs. To show the string that
    # the solution returned, call the compiled tests again with the input of
    # each failing test that expects one string.
    # Each line read is: test id, entry point, base64 of the input values.
    actual_json='{}'
    while IFS=$'\t' read -r id entry input; do
        actual=$(run_entry "${entry}" "$(base64 -d <<< "${input}")") || continue
        actual_json=$(jq --arg id "${id}" --arg actual "${actual}" \
            '. + {($id): $actual}' <<< "${actual_json}")
    done < <(jq -r --argjson info "${test_info_json}" --arg output "${test_output}" '
        [$output | scan("dataset: ([0-9]+)\\.[0-9]+:") | .[0] | tonumber] as $failed |
        $info[] |
        select(.id as $id | $failed | index($id)) |
        (.test_code | split("\n")) as $code |
        [$code[] | capture("^input\\s*\\{(?<values>.*)\\}\\s*$") | .values] as $inputs |
        [$code[] | capture("^output\\s*\\{(?<values>.*)\\}\\s*$") | .values] as $outputs |
        select(($inputs | length) == 1 and ($outputs | length) == 1
               and ($outputs[0] | test("^\\s*\"([^\"\\\\]|\\\\.)*\"\\s*$"))) |
        ([$code[] | capture("^entry:\\s*(?<entry>\\S+)") | .entry][0] // "main") as $entry |
        [.id, $entry, ($inputs[0] | @base64)] | @tsv
    ' <<< 'null')

    jq -n \
        --argjson features "${features}" \
        --argjson info "${test_info_json}" \
        --argjson actual "${actual_json}" \
        --arg output "${test_output}" '

        def test_id:
            [capture("dataset: (?<id>[0-9]+)\\.[0-9]+:\\s*$")][0].id
            | if . then tonumber else null end;

        def parse_failures:
            split("\n") |
            reduce .[] as $line (
                {current: null, failures: []};
                if (($line | contains("Entry point:")) and ($line | contains("dataset:"))) then
                    (if .current then .failures += [.current] else . end)
                    | .current = {id: ($line | test_id), message: ""}
                elif .current then
                    .current.message += (
                        if .current.message != "" then "\n" + $line else $line end
                    )
                else . end
            ) | if .current then .failures += [.current] else . end
            | .failures
            | map(.message |= sub("\n+[0-9]+/[0-9]+ passed\\.\\s*$"; "") | .message |= sub("\n+$"; ""));

        def hex: "0123456789ABCDEF" as $digits |
            $digits[(. / 16 | floor):(. / 16 | floor) + 1] + $digits[(. % 16):(. % 16) + 1];

        # Futhark prints a string result as a byte array; show it as a string again.
        # Values of other types are unchanged.
        def show_value:
            . as $value |
            if . == "empty([0]u8)" then "\"\""
            elif test("^\\[[0-9]+u8(, [0-9]+u8)*\\]$") then
                (try (gsub("u8"; "") | fromjson | map("%" + hex) | join("") | @urid | tojson)
                 catch $value)
            else . end;

        # The expected and actual strings of a test, when we have them
        def strings:
            ($actual[.id | tostring] // null) as $got |
            if $got == null then [] else
                [ "Expected: " + ([.test_code | split("\n")[]
                                   | capture("^output\\s*\\{\\s*(?<values>.*?)\\s*\\}\\s*$") | .values][0]),
                  "Actual:   " + ([$got | split("\n")[] | select(. != "") | show_value] | join(" ")) ]
            end;

        ($output | parse_failures) as $failures |
        ([$info[].id]) as $ids |
        [
            $info[] |
            .id as $id |
            [$failures[] | select(.id == $id) | .message] as $messages |
            strings as $strings |
            del(.id) +
            if ($messages | length) > 0 then
                {status: "fail", message: ($messages + $strings | join("\n"))}
            else
                {status: "pass"}
            end
        ] as $tests |

        if ($failures | length) == 0
            or any($failures[]; .id as $id | $ids | index($id) | not) then
            # The run failed in a way we cannot attribute to tests.
            {features: $features, status: "error", message: $output[:65535]}
        else
            {features: $features, status: "fail", tests: $tests}
        end
    ' > "${results_file}"
fi

echo "${slug}: done"
