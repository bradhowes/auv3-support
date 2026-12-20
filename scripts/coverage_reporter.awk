# awk script to generate single coverage value from xccov results that span multiple targets
#
# Example output from `xccov view --report --only-targets`:
#
# ID Name                    # Source Files Coverage
# -- ----------------------- -------------- ------------------
# 0  AUv3Component           11             86.19% (362/420)
# 1  AUv3ComponentTests      16             92.43% (928/1004)
# 2  AUv3Demo.app            1              96.30% (26/27)
# 3  AUv3DemoExtension.appex 5              84.00% (105/125)
# 4  AUv3DemoUITests.xctest  1              58.33% (161/276)
# 5  AUv3Host                17             80.98% (1643/2029)
# 6  AUv3HostTests           23             86.97% (2637/3032)
# 7  AUv3Shared              9              87.13% (149/171)
# 8  AUv3SharedTests         11             84.98% (249/293)
#
# Above we are only interested in the three targets: AUv3Component, AUv3Host, and AUv3Shared. We match lines with those
# values, grab the 5th element (eg. '(362/420)') and extract the two counts. We sum the numerator and denominator counts and
# return the final division multiplied by 100 to represent the total coverage.
#
# ```shell
# awk -v pat='^(AUv3Component|AUv3Host|AUv3Shared)$' -f scripts/coverage_reporter.awk coverage.txt
# 82%
# ```
#
# This is the fastest way to process xccov results as long as the components report do not contain test files. Otherwise, look
# at `coverage_reporter.sh` for an alternative but slower approach that performs additional filtering of the xccov results.
# / AUv3Shared | AUv3Component | AUv3Host / {
BEGIN {
    numer = 0.0;
    denom = 0.0;
}

$2 ~ pat {
    # Extract the numerator and denominator from "(362/420)"
    count = split($5, parts, "[()/]");
    # print "count:", count, "parts:", parts[2], parts[3];
    numer += parts[2];
    # print "numer:", numer;
    denom += parts[3];
    # print "denom:", denom;
}

END {
    print sprintf("%d%%", int(numer / denom * 100.0));
}
