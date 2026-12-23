(* Dates and times as people write them: "25/12/2026", "2026-12-25", "18:05".

   Who calls says how they are written, with a pattern. The value of a right one is always in the same
   form, the one a program and a database read: "2026-12-25", "18:05:00", "2026-12-25T18:05:00".
   Nothing here looks at the clock or at the time zone of the machine. *)
unit validator.date;

interface

uses
  SysUtils, validator.core;

type
  { The pattern: d or dd the day, M or MM the month, yyyy the year, H or HH the hour (0 to 23), m or
    mm the minutes, s or ss the seconds; any other character stands for itself. One letter takes one
    or two digits ("5/3/2026" and "05/03/2026" for "d/M/yyyy"), two letters want two. A pattern has
    the three parts of a date, or hour and minutes (seconds are optional), or both.

    The faults: 'format' (not written like the pattern), 'invalid' (written like the pattern, but it
    does not exist: 31/02/2026, 29/02/2027, 25:00), 'min', 'max'. }
  TDateValidator = class(TValidator)
  private
    FPattern, FMin, FMax: string;
    FHasDate, FHasTime: Boolean;
  public
    { AMin, AMax: in the form of the value ("2026-01-01" for a pattern with a date alone), '' for no
      limit. Raises for a pattern or a limit that is not right. }
    constructor Create(const AName, APattern, AMin, AMax: string);
    function Validate(const Text: string; out Value: string): string; override;
    { The same, with the parts; those the pattern does not have are 0. }
    function Parse(const Text: string; out Year, Month, Day, Hour, Minute, Second: Int): string;
    property Pattern: string read FPattern;
    property HasDate: Boolean read FHasDate;
    property HasTime: Boolean read FHasTime;
    property Min: string read FMin;
    property Max: string read FMax;
  end;

function IsLeapYear(Year: Int): Boolean;
{ 0 for a month that is not one. }
function DaysInMonth(Year, Month: Int): Int;

{ Shared instances: "2026-12-25" ('date'), "25/12/2026" or "5/3/2026" ('date'), "18:05" or "8:05"
  ('time'), "2026-12-25T18:05" ('datetime'), "25/12/2026 18:05" ('datetime'). }
function IsoDateValidator: TDateValidator;
function ItalianDateValidator: TDateValidator;
function TimeValidator: TDateValidator;
function IsoDateTimeValidator: TDateValidator;
function ItalianDateTimeValidator: TDateValidator;

implementation

var
  GIsoDate, GItalianDate, GTime, GIsoDateTime, GItalianDateTime: TDateValidator;

function IsLeapYear(Year: Int): Boolean;
begin
  Result := ((Year mod 4 = 0) and (Year mod 100 <> 0)) or (Year mod 400 = 0);
end;

function DaysInMonth(Year, Month: Int): Int;
begin
  if (Month < 1) or (Month > 12) then
    Result := 0
  else if Month = 2 then
  begin
    if IsLeapYear(Year) then
      Result := 29
    else
      Result := 28;
  end
  else if (Month = 4) or (Month = 6) or (Month = 9) or (Month = 11) then
    Result := 30
  else
    Result := 31;
end;

function IsPatternLetter(Character: Int): Boolean;
begin
  { d M y H m s }
  Result := (Character = 100) or (Character = 77) or (Character = 121) or (Character = 72) or (Character = 109)
    or (Character = 115);
end;

function TwoDigits(Number: Int): string;
begin
  if Number < 10 then
    Result := '0' + IntToStr(Number)
  else
    Result := IntToStr(Number);
end;

function FourDigits(Number: Int): string;
begin
  Result := IntToStr(Number);
  while Length(Result) < 4 do
    Result := '0' + Result;
end;

{ Reads Text by Pattern. Seen says which letters the pattern had ("dMyHm"). 'format' when the text is
  not written like the pattern; '?' when the pattern itself is wrong. }
function ReadByPattern(const Pattern, Text: string; out Year, Month, Day, Hour, Minute, Second: Int;
  out Seen: string): string;
var
  PatternIndex, TextIndex, Letter, Run, Digits, Number, Wanted: Int;
begin
  Year := 0;
  Month := 0;
  Day := 0;
  Hour := 0;
  Minute := 0;
  Second := 0;
  Seen := '';
  PatternIndex := 0;
  TextIndex := 0;
  while PatternIndex < Length(Pattern) do
  begin
    Letter := Pattern[PatternIndex];
    if not IsPatternLetter(Letter) then
    begin
      if (TextIndex >= Length(Text)) or (Text[TextIndex] <> Letter) then
        Exit(FaultFormat);
      TextIndex := TextIndex + 1;
      PatternIndex := PatternIndex + 1;
      Continue;
    end;
    Run := 0;
    while (PatternIndex < Length(Pattern)) and (Pattern[PatternIndex] = Letter) do
    begin
      Run := Run + 1;
      PatternIndex := PatternIndex + 1;
    end;
    { the year has four letters, the others one or two; each part once }
    if ((Letter = 121) and (Run <> 4)) or ((Letter <> 121) and (Run > 2)) or (Pos(Chr(Letter), Seen) >= 0) then
      Exit('?');
    Seen := Seen + Chr(Letter);
    if Letter = 121 then
      Wanted := 4
    else
      Wanted := 2;
    Digits := 0;
    Number := 0;
    while (TextIndex < Length(Text)) and (Digits < Wanted) and ValidatorIsDigit(Text[TextIndex]) do
    begin
      Number := Number * 10 + (Text[TextIndex] - 48);
      Digits := Digits + 1;
      TextIndex := TextIndex + 1;
    end;
    if (Digits = 0) or ((Run > 1) and (Digits <> Wanted)) then
      Exit(FaultFormat);
    if Letter = 100 then
      Day := Number
    else if Letter = 77 then
      Month := Number
    else if Letter = 121 then
      Year := Number
    else if Letter = 72 then
      Hour := Number
    else if Letter = 109 then
      Minute := Number
    else
      Second := Number;
  end;
  if TextIndex <> Length(Text) then
    Exit(FaultFormat);
  Result := FaultNone;
end;

{ The letters of a pattern, each once ("dMyHm"). False for a pattern that is not one. }
function ScanPattern(const Pattern: string; out Seen: string): Boolean;
var
  Index, Letter, Run: Int;
begin
  Seen := '';
  Index := 0;
  while Index < Length(Pattern) do
  begin
    Letter := Pattern[Index];
    if not IsPatternLetter(Letter) then
    begin
      Index := Index + 1;
      Continue;
    end;
    Run := 0;
    while (Index < Length(Pattern)) and (Pattern[Index] = Letter) do
    begin
      Run := Run + 1;
      Index := Index + 1;
    end;
    if ((Letter = 121) and (Run <> 4)) or ((Letter <> 121) and (Run > 2)) or (Pos(Chr(Letter), Seen) >= 0) then
      Exit(False);
    Seen := Seen + Chr(Letter);
  end;
  Result := True;
end;

constructor TDateValidator.Create(const AName, APattern, AMin, AMax: string);
var
  Wanted: Int;
  Seen: string;
  DateLetters, TimeLetters: Int;
begin
  inherited Create(AName);
  if not ScanPattern(APattern, Seen) then
    raise Exception.Create('TDateValidator: the pattern "' + APattern + '" is not one (d dd M MM yyyy H HH m mm s ss)');
  DateLetters := 0;
  TimeLetters := 0;
  if Pos('d', Seen) >= 0 then
    DateLetters := DateLetters + 1;
  if Pos('M', Seen) >= 0 then
    DateLetters := DateLetters + 1;
  if Pos('y', Seen) >= 0 then
    DateLetters := DateLetters + 1;
  if Pos('H', Seen) >= 0 then
    TimeLetters := TimeLetters + 1;
  if Pos('m', Seen) >= 0 then
    TimeLetters := TimeLetters + 1;
  if ((DateLetters <> 0) and (DateLetters <> 3)) or ((TimeLetters <> 0) and (TimeLetters <> 2))
    or ((Pos('s', Seen) >= 0) and (TimeLetters <> 2)) or (DateLetters + TimeLetters = 0) then
    raise Exception.Create('TDateValidator: the pattern "' + APattern
      + '" wants day, month and year, or hour and minutes, or both');
  FPattern := APattern;
  FHasDate := DateLetters = 3;
  FHasTime := TimeLetters = 2;
  { the limits are compared as texts: they must be as long as a value }
  Wanted := 0;
  if FHasDate then
    Wanted := 10;
  if FHasTime then
    Wanted := Wanted + 8;
  if FHasDate and FHasTime then
    Wanted := Wanted + 1;
  if ((AMin <> '') and (Length(AMin) <> Wanted)) or ((AMax <> '') and (Length(AMax) <> Wanted)) then
    raise Exception.Create('TDateValidator: the limits are written like the value ("2026-12-25", "18:05:00", "2026-12-25T18:05:00")');
  FMin := AMin;
  FMax := AMax;
end;

function TDateValidator.Parse(const Text: string; out Year, Month, Day, Hour, Minute, Second: Int): string;
var
  Seen, Trimmed: string;
begin
  Trimmed := ValidatorTrim(Text);
  if Trimmed = '' then
  begin
    Year := 0;
    Month := 0;
    Day := 0;
    Hour := 0;
    Minute := 0;
    Second := 0;
    Exit(FaultEmpty);
  end;
  Result := ReadByPattern(FPattern, Trimmed, Year, Month, Day, Hour, Minute, Second, Seen);
  if Result <> FaultNone then
    Exit;
  if FHasDate and ((Year < 1) or (Day < 1) or (Day > DaysInMonth(Year, Month))) then
    Exit(FaultInvalid);
  if FHasTime and ((Hour > 23) or (Minute > 59) or (Second > 59)) then
    Exit(FaultInvalid);
end;

function TDateValidator.Validate(const Text: string; out Value: string): string;
var
  Year, Month, Day, Hour, Minute, Second: Int;
  Plain: string;
begin
  Value := '';
  Result := Parse(Text, Year, Month, Day, Hour, Minute, Second);
  if Result <> FaultNone then
    Exit;
  Plain := '';
  if FHasDate then
    Plain := FourDigits(Year) + '-' + TwoDigits(Month) + '-' + TwoDigits(Day);
  if FHasDate and FHasTime then
    Plain := Plain + 'T';
  if FHasTime then
    Plain := Plain + TwoDigits(Hour) + ':' + TwoDigits(Minute) + ':' + TwoDigits(Second);
  if (FMin <> '') and (Plain < FMin) then
    Exit(FaultMin);
  if (FMax <> '') and (Plain > FMax) then
    Exit(FaultMax);
  Value := Plain;
end;

function IsoDateValidator: TDateValidator;
begin
  Result := GIsoDate;
end;

function ItalianDateValidator: TDateValidator;
begin
  Result := GItalianDate;
end;

function TimeValidator: TDateValidator;
begin
  Result := GTime;
end;

function IsoDateTimeValidator: TDateValidator;
begin
  Result := GIsoDateTime;
end;

function ItalianDateTimeValidator: TDateValidator;
begin
  Result := GItalianDateTime;
end;

initialization
  GIsoDate := TDateValidator.Create('date', 'yyyy-MM-dd', '', '');
  GItalianDate := TDateValidator.Create('date', 'd/M/yyyy', '', '');
  GTime := TDateValidator.Create('time', 'H:mm', '', '');
  GIsoDateTime := TDateValidator.Create('datetime', 'yyyy-MM-ddTHH:mm', '', '');
  GItalianDateTime := TDateValidator.Create('datetime', 'd/M/yyyy H:mm', '', '');

end.
