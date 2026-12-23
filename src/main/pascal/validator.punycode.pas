(* Punycode (RFC 3492): how a name with letters outside ASCII is written with ASCII letters alone, as
   the domain name system wants it ("münchen" is "xn--mnchen-3ya").

   This is the encoding, with the lowering of capitals for Latin, Greek and Cyrillic letters. It is
   not the whole of IDNA: no normalisation of composed characters, no table of the characters that a
   name may not have. A name pasted from a browser's address bar is already in the form this wants. *)
unit validator.punycode;

interface

uses
  SysUtils, Generics.Collections;

{ The code points of a text in UTF-8. False when the text is not well-formed UTF-8. }
function Utf8ToCodePoints(const Text: string; Points: TList<Int>): Boolean;
function CodePointToUtf8(Point: Int): string;
{ The small letter of a capital, for ASCII, Latin-1, Latin Extended-A, Greek and Cyrillic; any
  other code point as it is. }
function LowerCodePoint(Point: Int): Int;
{ One label (no dots) to Punycode, without the "xn--" in front. False when it cannot be encoded. }
function PunycodeEncode(const Text: string; out Encoded: string): Boolean;
function PunycodeDecode(const Encoded: string; out Text: string): Boolean;
{ A label as the domain name system wants it: lowered, and with "xn--" and Punycode when it has
  letters outside ASCII. False when it is not UTF-8. }
function LabelToAscii(const Text: string; out Ascii: string): Boolean;

implementation

const
  Base = 36;
  MinThreshold = 1;
  MaxThreshold = 26;
  Skew = 38;
  Damp = 700;
  InitialBias = 72;
  InitialPoint = 128;
  HighestPoint = 1114111;

function Utf8ToCodePoints(const Text: string; Points: TList<Int>): Boolean;
var
  Index, First, Following, Point, Smallest, Step: Int;
begin
  Result := False;
  Index := 0;
  while Index < Length(Text) do
  begin
    First := Text[Index];
    if First < 128 then
    begin
      Following := 0;
      Point := First;
      Smallest := 0;
    end
    else if (First >= 194) and (First <= 223) then
    begin
      Following := 1;
      Point := First - 192;
      Smallest := 128;
    end
    else if (First >= 224) and (First <= 239) then
    begin
      Following := 2;
      Point := First - 224;
      Smallest := 2048;
    end
    else if (First >= 240) and (First <= 244) then
    begin
      Following := 3;
      Point := First - 240;
      Smallest := 65536;
    end
    else
      Exit;
    if Index + Following >= Length(Text) then
      Exit;
    for Step := 1 to Following do
    begin
      if (Text[Index + Step] < 128) or (Text[Index + Step] > 191) then
        Exit;
      Point := Point * 64 + (Text[Index + Step] - 128);
    end;
    { the shortest form only, no halves of a surrogate pair, nothing past the last code point }
    if (Point < Smallest) or ((Point >= 55296) and (Point <= 57343)) or (Point > HighestPoint) then
      Exit;
    Points.Add(Point);
    Index := Index + Following + 1;
  end;
  Result := True;
end;

function CodePointToUtf8(Point: Int): string;
begin
  if Point < 128 then
    Result := Chr(Point)
  else if Point < 2048 then
    Result := Chr(192 + Point div 64) + Chr(128 + Point mod 64)
  else if Point < 65536 then
    Result := Chr(224 + Point div 4096) + Chr(128 + (Point div 64) mod 64) + Chr(128 + Point mod 64)
  else
    Result := Chr(240 + Point div 262144) + Chr(128 + (Point div 4096) mod 64) + Chr(128 + (Point div 64) mod 64)
      + Chr(128 + Point mod 64);
end;

function LowerCodePoint(Point: Int): Int;
begin
  Result := Point;
  if (Point >= 65) and (Point <= 90) then
    Result := Point + 32
  { Latin-1: À to Þ, but not the multiplication sign }
  else if (Point >= 192) and (Point <= 222) and (Point <> 215) then
    Result := Point + 32
  { Latin Extended-A: pairs, capital first; where the pairs start on an odd code point the capital is odd }
  else if ((Point >= 256) and (Point <= 303)) or ((Point >= 306) and (Point <= 311))
    or ((Point >= 330) and (Point <= 375)) then
  begin
    if Point mod 2 = 0 then
      Result := Point + 1;
  end
  else if ((Point >= 313) and (Point <= 328)) or ((Point >= 377) and (Point <= 382)) then
  begin
    if Point mod 2 = 1 then
      Result := Point + 1;
  end
  else if Point = 376 then
    Result := 255
  { Greek: Α to Ω, but not the unassigned one in the middle }
  else if (Point >= 913) and (Point <= 937) and (Point <> 930) then
    Result := Point + 32
  { Cyrillic: Ѐ to Џ, then А to Я }
  else if (Point >= 1024) and (Point <= 1039) then
    Result := Point + 80
  else if (Point >= 1040) and (Point <= 1071) then
    Result := Point + 32;
end;

function DigitOf(Value: Int): string;
begin
  if Value < 26 then
    Result := Chr(97 + Value)
  else
    Result := Chr(22 + Value);
end;

function ValueOf(Character: Int): Int;
begin
  if (Character >= 48) and (Character <= 57) then
    Result := Character - 22
  else if (Character >= 65) and (Character <= 90) then
    Result := Character - 65
  else if (Character >= 97) and (Character <= 122) then
    Result := Character - 97
  else
    Result := -1;
end;

function Adapt(Delta, PointCount: Int; First: Boolean): Int;
var
  Rest, Steps: Int;
begin
  if First then
    Rest := Delta div Damp
  else
    Rest := Delta div 2;
  Rest := Rest + Rest div PointCount;
  Steps := 0;
  while Rest > ((Base - MinThreshold) * MaxThreshold) div 2 do
  begin
    Rest := Rest div (Base - MinThreshold);
    Steps := Steps + Base;
  end;
  Result := Steps + ((Base - MinThreshold + 1) * Rest) div (Rest + Skew);
end;

function ThresholdAt(Position, Bias: Int): Int;
begin
  if Position <= Bias then
    Result := MinThreshold
  else if Position >= Bias + MaxThreshold then
    Result := MaxThreshold
  else
    Result := Position - Bias;
end;

function EncodePoints(Points: TList<Int>; out Encoded: string): Boolean;
var
  Index, Current, Smallest, Handled, BasicCount, Bias, Position, Threshold: Int;
  Delta, Rest: Int64;
begin
  Encoded := '';
  for Index := 0 to Points.Count - 1 do
    if Points[Index] < 128 then
      Encoded := Encoded + Chr(Points[Index]);
  BasicCount := Length(Encoded);
  Handled := BasicCount;
  if BasicCount > 0 then
    Encoded := Encoded + '-';
  Current := InitialPoint;
  Delta := 0;
  Bias := InitialBias;
  while Handled < Points.Count do
  begin
    Smallest := HighestPoint + 1;
    for Index := 0 to Points.Count - 1 do
      if (Points[Index] >= Current) and (Points[Index] < Smallest) then
        Smallest := Points[Index];
    Delta := Delta + Int64(Smallest - Current) * (Handled + 1);
    if Delta > 2000000000 then
    begin
      Encoded := '';
      Exit(False);
    end;
    Current := Smallest;
    for Index := 0 to Points.Count - 1 do
    begin
      if Points[Index] < Current then
        Delta := Delta + 1;
      if Points[Index] = Current then
      begin
        Rest := Delta;
        Position := Base;
        while True do
        begin
          Threshold := ThresholdAt(Position, Bias);
          if Rest < Threshold then
            Break;
          Encoded := Encoded + DigitOf(Threshold + Int((Rest - Threshold) mod (Base - Threshold)));
          Rest := (Rest - Threshold) div (Base - Threshold);
          Position := Position + Base;
        end;
        Encoded := Encoded + DigitOf(Int(Rest));
        Bias := Adapt(Int(Delta), Handled + 1, Handled = BasicCount);
        Delta := 0;
        Handled := Handled + 1;
      end;
    end;
    Delta := Delta + 1;
    Current := Current + 1;
  end;
  Result := True;
end;

function PunycodeEncode(const Text: string; out Encoded: string): Boolean;
var
  Points: TList<Int>;
begin
  Encoded := '';
  Points := TList<Int>.Create();
  Result := Utf8ToCodePoints(Text, Points) and EncodePoints(Points, Encoded);
end;

function PunycodeDecode(const Encoded: string; out Text: string): Boolean;
var
  Points: TList<Int>;
  Index, LastDash, Current, Bias, Position, Threshold, Digit, Before: Int;
  Place, Weight: Int64;
begin
  Text := '';
  Result := False;
  Points := TList<Int>.Create();
  LastDash := -1;
  for Index := 0 to Length(Encoded) - 1 do
  begin
    if Encoded[Index] >= 128 then
      Exit;
    if Encoded[Index] = 45 then
      LastDash := Index;
  end;
  for Index := 0 to LastDash - 1 do
    Points.Add(Encoded[Index]);
  Index := LastDash + 1;
  Current := InitialPoint;
  Place := 0;
  Bias := InitialBias;
  while Index < Length(Encoded) do
  begin
    Before := Int(Place);
    Weight := 1;
    Position := Base;
    while True do
    begin
      if Index >= Length(Encoded) then
        Exit;
      Digit := ValueOf(Encoded[Index]);
      Index := Index + 1;
      if Digit < 0 then
        Exit;
      Place := Place + Digit * Weight;
      if Place > 2000000000 then
        Exit;
      Threshold := ThresholdAt(Position, Bias);
      if Digit < Threshold then
        Break;
      Weight := Weight * (Base - Threshold);
      if Weight > 2000000000 then
        Exit;
      Position := Position + Base;
    end;
    Bias := Adapt(Int(Place) - Before, Points.Count + 1, Before = 0);
    Current := Current + Int(Place div (Points.Count + 1));
    Place := Place mod (Points.Count + 1);
    if Current > HighestPoint then
      Exit;
    Points.Insert(Int(Place), Current);
    Place := Place + 1;
  end;
  for Index := 0 to Points.Count - 1 do
    Text := Text + CodePointToUtf8(Points[Index]);
  Result := True;
end;

function LabelToAscii(const Text: string; out Ascii: string): Boolean;
var
  Points: TList<Int>;
  Index: Int;
  Plain: Boolean;
  Encoded: string;
begin
  Ascii := '';
  Points := TList<Int>.Create();
  if not Utf8ToCodePoints(Text, Points) then
    Exit(False);
  Plain := True;
  for Index := 0 to Points.Count - 1 do
  begin
    Points[Index] := LowerCodePoint(Points[Index]);
    if Points[Index] >= 128 then
      Plain := False;
  end;
  if Plain then
  begin
    for Index := 0 to Points.Count - 1 do
      Ascii := Ascii + Chr(Points[Index]);
    Exit(True);
  end;
  Result := EncodePoints(Points, Encoded);
  if Result then
    Ascii := 'xn--' + Encoded;
end;

end.
