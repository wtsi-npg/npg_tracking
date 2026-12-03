use strict;
use warnings;
use Test::More tests => 19;
use Test::Exception;
use t::dbic_util;

use_ok( q{npg_tracking::Schema::Result::RunStatus} );

my $schema = t::dbic_util->new->test_schema();

my $rs;
lives_ok {
  $rs = $schema->resultset( q{RunStatus} )->search({
    id_run_status => 1,
  });
} q{obtain a result set ok};

isa_ok( $rs, q{DBIx::Class::ResultSet}, q{$rs} );

my $row = $rs->next();
isa_ok( $row, q{npg_tracking::Schema::Result::RunStatus});
is( $row->id_run(), 1, q{id_run obtained correctly} );
is( $row->description(), q{run pending}, q{description is correct} );
is($row->summary(), 'Run 1 was assigned status "run pending"',
  'correct summary string');
is($row->information(),
  'Run 1 was assigned status "run pending" on 2007-06-05 10:04:23 by joe_admin',
  'correct information string');
ok(!$row->is_reportable(), 'status is not reportable');

my @followers_report_statuses = ('qc review pending', 'qc complete');
my @rows = $schema->resultset( q{RunStatusDict} )->search({
             description => \@followers_report_statuses})->all();
my @followers_report_statuses_ids = map {$_->id_run_status_dict() } @rows;
@followers_report_statuses = map {$_->description() } @rows;

my $count = scalar @followers_report_statuses;
is (scalar @followers_report_statuses_ids, $count, 'two ids');

my $i = 0;
while ($i < $count) {
  my $id     = $followers_report_statuses_ids[$i];
  my $status = $followers_report_statuses[$i];
  lives_ok { $row->update({id_run_status_dict => $id}) } "status updated to $status";
  is($row->summary(), qq{Run 1 was assigned status "$status"},
    'correct summary string');
  is($row->information(),
    qq{Run 1 was assigned status "$status" on 2007-06-05 10:04:23 by joe_admin},
    'correct information string');
  ok($row->is_reportable(), qq{Status "$status" is reportable});
  $i++;
}

subtest 'reportable statuses depend on the platform' => sub {
  plan tests => 7;

  # Mutate the Run and RunStatus as required to check is_reportable
  # Starting with already the Illumina run from above
  my $run = $row->run;
  my $archived_id = $schema->resultset( q{RunStatusDict} )->search(
    {description => 'run archived'})->next()->id_run_status_dict();
  my $qc_complete_id = $schema->resultset( q{RunStatusDict} )->search(
    {description => 'qc complete'})->next()->id_run_status_dict();

  $row->update({id_run_status_dict => $archived_id});
  ok(!$row->is_reportable(), '"run archived" status is not reportable for Illumina run');

  # Elembio and Ultima instruments should report when they reach 'run archived'
  my @manufacturers = $schema->resultset( q{Manufacturer} )->search({
    -or => [
      {name => 'Element Biosciences'},
      {name => 'Ultima Genomics'}
    ]
  })->all;
  my @formats = map {$_->instrument_formats} @manufacturers;

  for my $format (@formats) {
    $run->update({id_instrument_format => $format->id_instrument_format});
    $row->discard_changes();
    my $manufacturer = $row->run->instrument_format->manufacturer->name;
    $row->update({id_run_status_dict => $archived_id});
    ok($row->is_reportable(), "run archived status is reportable for $manufacturer run");
    $row->update({id_run_status_dict => $qc_complete_id});
    ok(!$row->is_reportable(), "qc complete status is not reportable for $manufacturer run");
  }
};

1;
