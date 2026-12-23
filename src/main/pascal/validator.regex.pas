(* A text that must have a shape, said with a regular expression of Blaise's Text.Regex. *)
unit validator.regex;

interface

uses
  SysUtils, Generics.Collections, Text.Regex, validator.core;

const
  (* what a pattern may cost on one text before the text is refused *)
  RegexStepLimit = 100000;

type
  (* The whole text, without the spaces around, must match the pattern. The value is that text.
     The only faults are 'empty' and 'format'.

     A pattern can be written so that some texts cost a time that doubles with every character
     ("(a+)+b"). Text.Regex counts its steps, and past AStepLimit the text is refused: a slow
     pattern makes a wrong answer, not a program that stops answering. That matters when the text
     comes from a stranger; when the PATTERN comes from a stranger, nothing here makes it safe to
     use. *)
  TRegexValidator = class(TValidator)
  private
    FRegex: TRegex;
    FPattern: string;
  public
    (* Raises ERegexSyntaxError for a pattern that is not one. *)
    constructor Create(const AName, APattern: string; ACaseSensitive: Boolean; AStepLimit: Int);
    function Validate(const Text: string; out Value: string): string; override;
    (* What the groups of the pattern caught in Text, in order; nil when Text does not match. *)
    function Groups(const Text: string): TList<String>;
    property Pattern: string read FPattern;
  end;

implementation

constructor TRegexValidator.Create(const AName, APattern: string; ACaseSensitive: Boolean; AStepLimit: Int);
var
  Options: TRegexOptions;
begin
  inherited Create(AName);
  FPattern := APattern;
  { the options in a variable, not as a set written in the call: Text.Regex says why }
  Options := NoOptions();
  if not ACaseSensitive then
    Options := [roIgnoreCase];
  FRegex := TRegex.Create('^(?:' + APattern + ')$', Options);
  FRegex.StepLimit := AStepLimit;
end;

function TRegexValidator.Groups(const Text: string): TList<String>;
var
  Found: TMatch;
  Matched: Boolean;
  Index: Int;
begin
  Result := nil;
  Matched := False;
  try
    Found := FRegex.Match(ValidatorTrim(Text));
    Matched := Found.Success;
  except
    on Problem: ERegexComplexity do
      Matched := False;
  end;
  if not Matched then
    Exit;
  Result := TList<String>.Create();
  for Index := 1 to FRegex.GroupCount do
    Result.Add(Found.GroupValue(Index));
end;

function TRegexValidator.Validate(const Text: string; out Value: string): string;
var
  Trimmed: string;
begin
  Value := '';
  Trimmed := ValidatorTrim(Text);
  if Trimmed = '' then
    Exit(FaultEmpty);
  if Groups(Trimmed) = nil then
    Exit(FaultFormat);
  Value := Trimmed;
  Result := FaultNone;
end;

end.
