#!/usr/bin/env raku

use v6.d;

my $test-dir = 't';
my @test-files = $test-dir.IO.dir.grep( { .extension ~~ 'rakutest' } ).sort;

say "=== Running App::MonitorManager Test Suite ===\n";

my $total-tests = 0;
my $total-passed = 0;
my $total-failed = 0;

for @test-files -> $test-file {
    say "Running {$test-file.basename}...";
    
    my $proc = run('raku', '-I', 'lib', $test-file.Str, :out, :err);
    
    if $proc.exitcode == 0 {
        say "✓ {$test-file.basename} - PASSED";
        $total-passed++;
    } else {
        say "✗ {$test-file.basename} - FAILED";
        say "Error output:";
        say $proc.err.slurp-rest.indent(2);
        $total-failed++;
    }
    
    $total-tests++;
    say "";
}

say "=== Test Summary ===";
say "Total test files: $total-tests";
say "Passed: $total-passed";
say "Failed: $total-failed";

if $total-failed == 0 {
    say "\n🎉 All tests passed!";
    exit 0;
} else {
    say "\n❌ Some tests failed.";
    exit 1;
}
