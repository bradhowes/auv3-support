#!/bin/bash

# set -x

# The default code coverage output from `xcodebuild test -enableCodeCoverage YES` can be misleading since it may contain stats
# for the test files themselves depending on how the code is being tested. This script goes through the xcov archive and
# extracts those paths that have '/Sources/.*/' in them. It then queries `xccov` for the coverage stats for each matching file
# as JSON data, saving to a stats file. Finally, it uses `jq` to sum over the `coveredLines` and the `executableLines`
# attributes, writing out the division of the two as a percentage.

# shellcheck disable=SC2086
platform="${1}"
if [[ -z "${platform}" ]]; then
  echo "*** missing platform tag (iOS or macOS)"
  exit 1
fi

# Second argument is the pattern to use in "Sources/PAT/"
pattern="${2}"
if [[ -z "${pattern}" ]]; then
  echo "*** missing file pattern (eg. 'Foo.*')"
  exit 1
fi

archive="${PWD}/coverage/${platform}/TestResults.xcresult"
if [[ ! -d "${archive}" ]]; then
  echo "*** no archive found for platform '${platform}'"
  exit 1
fi

files="${PWD}/coverage/iOS/files.txt"
stats="${PWD}/coverage/iOS/stats.txt"

# Generate the list of source files to process. We only want non-test files from the package we are measuring.

pat="Sources/${pattern}/"

if [[ ! -f "${files}" ]]; then
  echo "-- creating '${files}' file"
  rm -f "${stats}"
  xcrun xccov view --archive --file-list "${archive}" | grep -E "${pat}" >"${files}"
  echo "-- created '${files}' file"
else
  echo "-- using existing '${files}' file"
fi

# For each source file, get its coverage stats as a JSON object. This is by far the slowest part of the script.
if [[ ! -f "${stats}" ]]; then
  echo "-- creating '${stats}' file"
  while read -r line; do
    xcrun xccov view --report --functions-for-file "${line}" --json "${archive}" >>"${stats}"
  done <"${files}"
  echo "-- created '${stats}' file"
else
  echo "-- using existing '${stats}' file"
fi

# The `$stats` file now has an entry for each file. Use `-s` to treat as one array instead of N arrays, then:
# - take first (only) element and get its `functions` attribute
# - for each function object, get the sum of the `coveredLines` and `executableLines` attributes as an array of two values
# - get sums of all of the file coverage sums as an array of two values
# - calculate the coverage percentage by operating on the two values
#
echo "-- calculating coverage:"
pct=$(jq -s 'map(first|.functions|[map(.coveredLines),map(.executableLines)|add])|[map(.[0]),map(.[1])|add]|.[0]/.[1]*100.0' <"${stats}")
printf "%.1f%%\n" "${pct}"
