program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  validator.checkdigit.tests,
  validator.code.tests,
  validator.net.tests,
  validator.value.tests,
  validator.local.tests;

begin
  Halt(RunAll());
end.
