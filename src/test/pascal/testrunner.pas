program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  validator.checkdigit.tests,
  validator.code.tests,
  validator.net.tests;

begin
  Halt(RunAll());
end.
