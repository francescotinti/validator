program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  validator.checkdigit.tests;

begin
  Halt(RunAll());
end.
