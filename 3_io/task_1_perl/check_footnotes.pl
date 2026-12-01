use strict;
use warnings;

my $path = shift @ARGV;
my $report_path = shift @ARGV // 'report.txt';

if (!defined $path) {
    print STDERR "usage: perl check_footnotes.pl <markdown> [report]\n";
    exit 2;
}
if (!-f $path) {
    print STDERR "error: file not found: $path\n";
    exit 2;
}

open(my $fh, '<', $path) or do {
    print STDERR "error: cannot open $path: $!\n";
    exit 2;
};
my @lines = <$fh>;
close $fh;

my %defs;
my %refs;
my @duplicates;

my $in_fence = 0;
for my $i (0 .. $#lines) {
    my $lineno = $i + 1;
    my $line = $lines[$i];
    $line =~ s/\r?\n\z//;
    if ($line =~ /^\s*(?:```|~~~)/) {
        $in_fence = !$in_fence;
        next;
    }
    next if $in_fence;
    $line =~ s/(`+)(.*?)\1//g;
    $line =~ s/\\\[\^//g;
    if ($line =~ /^\s{0,3}\[\^([^\]\s]+)\]:/) {
        my $id = $1;
        if (exists $defs{$id}) {
            push @duplicates, { id => $id, line => $lineno, first => $defs{$id} };
        } else {
            $defs{$id} = $lineno;
        }
        $line =~ s/^\s{0,3}\[\^[^\]\s]+\]:/ /;
    }
    while ($line =~ /\[\^([^\]\s]+)\]/g) {
        my $id = $1;
        $refs{$id} //= $lineno;
    }
}

my @missing = sort { $refs{$a} <=> $refs{$b} } grep { !exists $defs{$_} } keys %refs;
my @unused = sort { $defs{$a} <=> $defs{$b} } grep { !exists $refs{$_} } keys %defs;
my $errors = @missing + @unused + @duplicates;

open(my $out, '>', $report_path) or do {
    print STDERR "error: cannot write $report_path: $!\n";
    exit 2;
};

print $out "footnote check: $path\n";
print $out "references: " . scalar(keys %refs) . ", definitions: " . scalar(keys %defs) . "\n\n";

if (@missing) {
    print $out "missing definitions (" . scalar(@missing) . "):\n";
    for my $id (@missing) {
        print $out "  line $refs{$id}: [^$id]\n";
    }
    print $out "\n";
}

if (@unused) {
    print $out "unused definitions (" . scalar(@unused) . "):\n";
    for my $id (@unused) {
        print $out "  line $defs{$id}: [^$id]\n";
    }
    print $out "\n";
}

if (@duplicates) {
    print $out "duplicate definitions (" . scalar(@duplicates) . "):\n";
    for my $item (@duplicates) {
        print $out "  line $item->{line}: [^$item->{id}], first at line $item->{first}\n";
    }
    print $out "\n";
}

if ($errors == 0) {
    print $out "result: no issues\n";
}
close $out;

print "report: $report_path\n";
print "references: " . scalar(keys %refs) . ", definitions: " . scalar(keys %defs) . "\n";
print "missing definitions: " . scalar(@missing) . "\n";
print "unused definitions: " . scalar(@unused) . "\n";
print "duplicate definitions: " . scalar(@duplicates) . "\n";

exit($errors ? 1 : 0);
