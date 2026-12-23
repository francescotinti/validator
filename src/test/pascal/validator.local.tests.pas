(* Italy, the European Union, telephone numbers. The numbers here were checked with a second
   implementation (python-stdnum) before being written; none is known to be of a real person. *)
unit validator.local.tests;

interface

uses
  blaise.testing, SysUtils, Classes, Generics.Collections,
  validator.core, validator.it, validator.eu, validator.phone;

type
  TLocalTests = class(TTestCase)
  private
    function Told(Validator: TValidator; const Text: string): string;
    procedure AllTold(Validator: TValidator; const Expected, Texts: string);
  published
    procedure TestTaxCodeOfAPerson;
    procedure TestTaxCodeWithLettersForDigits;
    procedure TestTaxCodeOfACompany;
    procedure TestItalianVat;
    procedure TestPostcode;
    procedure TestEuVatWithCheckDigits;
    procedure TestEuVatByShape;
    procedure TestEuVatWriting;
    procedure TestEuVatWithoutTheCountry;
    procedure TestPhone;
    procedure TestPhoneWithoutThePrefix;
    procedure TestSharedBetweenThreads;
  end;

implementation

function TLocalTests.Told(Validator: TValidator; const Text: string): string;
var
  Fault, Value: string;
begin
  Fault := Validator.Validate(Text, Value);
  if Fault = FaultNone then
    Result := 'ok ' + Value
  else
  begin
    AssertEquals('no value with a fault', '', Value);
    Result := Fault;
  end;
end;

procedure TLocalTests.AllTold(Validator: TValidator; const Expected, Texts: string);
var
  List: TList<String>;
  Index: Int;
begin
  List := ValidatorSplit(Texts, 124);
  for Index := 0 to List.Count - 1 do
    AssertEquals('[' + List[Index] + ']', Expected, Told(Validator, List[Index]));
end;

procedure TLocalTests.TestTaxCodeOfAPerson;
var
  Code: TItalianTaxCodeValidator;
begin
  Code := ItalianTaxCodeValidator();
  AssertEquals('ittaxcode', Code.Name);
  AssertEquals('ok RSSMRA85T10A562S', Told(Code, 'RSSMRA85T10A562S'));
  AssertEquals('ok RSSMRA85T10A562S', Told(Code, ' rssmra85t10a562s '));
  AssertEquals('ok RSSMRA85T10A562S', Told(Code, 'RSS MRA 85T10 A562S'));
  AssertEquals('a woman: 40 added to the day', 'ok RSSMRA85T50A562W', Told(Code, 'RSSMRA85T50A562W'));
  AllTold(Code, 'ok IMZTPD93B23H361C', 'IMZTPD93B23H361C');
  AssertEquals('ok CFVZFD64L27V025K', Told(Code, 'CFVZFD64L27V025K'));
  AssertEquals('ok NUNOHP36H05L958X', Told(Code, 'NUNOHP36H05L958X'));
  AssertEquals(FaultCheckDigit, Told(Code, 'RSSMRA85T10A562T'));
  AssertEquals(FaultCheckDigit, Told(Code, 'CPCWIV71P70C347F'));
  AssertEquals('two letters exchanged', FaultCheckDigit, Told(Code, 'RSSMRA85T10A526S'));
  AssertEquals('the 30th of February', FaultInvalid, Told(Code, 'RSSMRA85B30A562G'));
  AssertEquals('the 29th of February of 1985', FaultInvalid, Told(Code, 'RSSMRA85B29A562Z'));
  AssertEquals('of 2000', 'ok RSSMRA00B29A562C', Told(Code, 'RSSMRA00B29A562C'));
  AssertEquals('day 72', FaultInvalid, Told(Code, 'QIKDZT57S72O173D'));
  AssertEquals('F is not a month', FaultInvalid, Told(Code, 'DLANAG89F06O086D'));
  AllTold(Code, FaultFormat, 'RSSMRA85T10A562$|RSSMR185T10A562S|RSSMRA85T10AA62S|RSSMRA85T10A5621|RSSMRA85710A562S|RSSMRÀ85T10A562S');
  AllTold(Code, FaultLength, 'RSSMRA85T10A562|RSSMRA85T10A562SS|RSSMRA|1234567890');
  AssertEquals(FaultEmpty, Told(Code, '  '));
  AssertEquals('S', ItalianTaxCodeCheckLetter('RSSMRA85T10A562'));
  AssertEquals('', ItalianTaxCodeCheckLetter('RSSMRA85T10A56'));
  AssertEquals('', ItalianTaxCodeCheckLetter('rssmra85t10a562'));
end;

procedure TLocalTests.TestTaxCodeWithLettersForDigits;
var
  Code: TItalianTaxCodeValidator;
begin
  { when two people would have the same code, digits become letters from the right: 0 is L, 1 is M... }
  Code := ItalianTaxCodeValidator();
  AssertEquals('ok RSSMRA85T1LA56NK', Told(Code, 'RSSMRA85T1LA56NK'));
  AssertEquals('all seven', 'ok RSSMRAURTMLARSNL', Told(Code, 'RSSMRAURTMLARSNL'));
  AssertEquals('ok RATWSR63RS0Z537U', Told(Code, 'RATWSR63RS0Z537U'));
  AssertEquals('ok IJFWWB70T0TD946S', Told(Code, 'IJFWWB70T0TD946S'));
  AssertEquals('ok ANUGJK39S26K38VR', Told(Code, 'ANUGJK39S26K38VR'));
  AssertEquals('the check letter of the code with the digits', FaultCheckDigit, Told(Code, 'RSSMRA85T1LA56NH'));
  AssertEquals('A does not stand for a digit', FaultFormat, Told(Code, 'RSSMRA85T1AA562S'));
end;

procedure TLocalTests.TestTaxCodeOfACompany;
begin
  AssertTrue(ItalianTaxCodeValidator().AllowCompany);
  AssertFalse(ItalianPersonTaxCodeValidator().AllowCompany);
  AssertEquals('ok 00743110157', Told(ItalianTaxCodeValidator(), '00743110157'));
  AssertEquals(FaultCheckDigit, Told(ItalianTaxCodeValidator(), '00743110158'));
  AssertEquals(FaultLength, Told(ItalianPersonTaxCodeValidator(), '00743110157'));
  AssertEquals('ok RSSMRA85T10A562S', Told(ItalianPersonTaxCodeValidator(), 'RSSMRA85T10A562S'));
  AssertEquals('the prefix is of the VAT number, not of the tax code', FaultLength, Told(ItalianTaxCodeValidator(), 'IT00743110157'));
end;

procedure TLocalTests.TestItalianVat;
var
  Vat: TItalianVatValidator;
begin
  Vat := ItalianVatValidator();
  AssertEquals('itvat', Vat.Name);
  AllTold(Vat, 'ok 00743110157', '00743110157|IT00743110157|it 00743110157| 0074 3110 157 ');
  AllTold(Vat, 'ok 12345670017', '12345670017');
  AssertEquals('ok 66507501006', Told(Vat, '66507501006'));
  AssertEquals('ok 17302470152', Told(Vat, '17302470152'));
  AllTold(Vat, FaultCheckDigit, '00743110158|36024951007|00743110175');
  AssertEquals('no tax office 421', FaultInvalid, Told(Vat, '99274210006'));
  AssertEquals('no tax office 000', FaultInvalid, Told(Vat, '12345670009'));
  AssertEquals(FaultInvalid, Told(Vat, '00000000000'));
  AllTold(Vat, FaultLength, '0074311015|007431101570|1');
  AllTold(Vat, FaultFormat, '0074311015A|IT|DE00743110157|00743110157 IT|0074.311.0157');
  AssertEquals(FaultEmpty, Told(Vat, ''));
  AssertEquals('', ItalianVatFault('00743110157'));
  AssertEquals(FaultFormat, ItalianVatFault('IT00743110157'));
end;

procedure TLocalTests.TestPostcode;
begin
  AssertEquals('itpostcode', ItalianPostcodeValidator().Name);
  AllTold(ItalianPostcodeValidator(), 'ok 00118', ' 00118 ');
  AssertEquals('ok 00010', Told(ItalianPostcodeValidator(), '00010'));
  AssertEquals('ok 20121', Told(ItalianPostcodeValidator(), '20121'));
  AssertEquals('ok 98168', Told(ItalianPostcodeValidator(), '98168'));
  AllTold(ItalianPostcodeValidator(), FaultInvalid, '00000|00009|98169|99999');
  AllTold(ItalianPostcodeValidator(), FaultLength, '2012|201210');
  AllTold(ItalianPostcodeValidator(), FaultFormat, '2012A|20 121|I-20121');
end;

procedure TLocalTests.TestEuVatWithCheckDigits;
var
  Vat: TEuVatValidator;
  Countries, Each: TList<String>;
  Index: Int;
const
  { country, two right numbers, one of the right shape with wrong check digits }
  Cases = 'AT U28556078 U51919241 U88181112|BE 0626100851 0211047254 0626100852|DE 555842780 708039165 415334681|'
    + 'DK 24793745 93730275 75609145|EE 588435184 173240344 849796074|EL 804389711 790489459 353431863|'
    + 'FI 23043951 25937692 53906261|HR 44302905065 43058839069 61411180278|HU 27067688 92947173 41026773|'
    + 'IT 17302470152 48864769996 17302470153|LU 14364184 13424129 33413061|MT 88688175 85563628 35285456|'
    + 'PL 1407210532 0989014709 0847597015|PT 855325399 596981821 243587886|SI 78486297 10876979 92506851|'
    + 'BG 610119026 0004216066 610909952|CY 46457939T 09019666I 46478869D|CZ 331025258 5061261425 331324476|ES C64896020 64084914Z C64885489|FR KL000032502 HH126925346 KL041776415|'
    + 'IE 7843775C 7403227JJ 7843672T|LT 561896617 079695692716 561595910|LV 89344446046 82720219151 89314189248|NL 593289708B07 916461695B11 593919236B60|RO 27 582 20|'
    + 'SE 407337238701 676942987601 407458091401|SK 2761236368 8607031741 2760423517|XI HA860 537425090672 GD783';
begin
  Vat := EuVatValidator();
  AssertEquals('euvat', Vat.Name);
  Countries := ValidatorSplit(Cases, 124);
  AssertEquals('every checked country has its numbers here', ValidatorSplit(EuVatCheckedCountries, 32).Count, Countries.Count);
  for Index := 0 to Countries.Count - 1 do
  begin
    Each := ValidatorSplit(Countries[Index], 32);
    AssertTrue(Each[0], ValidatorHasWord(EuVatCheckedCountries, Each[0]));
    AssertEquals('ok ' + Each[0] + Each[1], Told(Vat, Each[0] + Each[1]));
    AssertEquals('ok ' + Each[0] + Each[2], Told(Vat, Each[0] + Each[2]));
    AssertEquals(Each[0] + Each[3], FaultCheckDigit, Told(Vat, Each[0] + Each[3]));
  end;
  { numbers seen in the examples of the tax offices }
  AllTold(Vat, 'ok DE136695976', 'DE136695976');
  AssertEquals('ok ATU13585627', Told(Vat, 'ATU13585627'));
  AssertEquals('ok BE0428759497', Told(Vat, 'BE0428759497'));
  AssertEquals('ok PL5260250274', Told(Vat, 'PL5260250274'));
  AssertEquals('ok PT501964843', Told(Vat, 'PT501964843'));
  AssertEquals('ok FI20774740', Told(Vat, 'FI20774740'));
  AssertEquals('ok DK13585628', Told(Vat, 'DK13585628'));
  AssertEquals('ok EL094259216', Told(Vat, 'EL094259216'));
  AssertEquals('ok LU15027442', Told(Vat, 'LU15027442'));
  AssertEquals('ok SI50223054', Told(Vat, 'SI50223054'));
  AssertEquals('ok HU12892312', Told(Vat, 'HU12892312'));
  AssertEquals('ok HR33392005961', Told(Vat, 'HR33392005961'));
  AssertEquals('ok EE100931558', Told(Vat, 'EE100931558'));
  AssertEquals('ok MT11679112', Told(Vat, 'MT11679112'));
  AssertEquals('a Belgian number begins with 0 or 1', FaultInvalid, Told(Vat, 'BE2307472641'));
  AssertEquals('the Italian tax office', FaultInvalid, Told(Vat, 'IT99274210006'));
end;

procedure TLocalTests.TestEuVatByShape;
var
  Vat: TEuVatValidator;
begin
  { numbers of the countries with more than one shape, and what is wrong in each }
  Vat := EuVatValidator();
  AllTold(Vat, 'ok NL004495445B01', 'NL004495445B01');
  AssertEquals('ok FR40303265045', Told(Vat, 'FR40303265045'));
  AssertEquals('letters in the French key', 'ok FRK7399859412', Told(Vat, 'FRK7399859412'));
  AssertEquals('ok ESB58378431', Told(Vat, 'ESB58378431'));
  AssertEquals('ok ESN71387575', Told(Vat, 'ESN71387575'));
  AssertEquals('ok IE6388047V', Told(Vat, 'IE6388047V'));
  AssertEquals('ok IE3043342KI', Told(Vat, 'IE3043342KI'));
  AssertEquals('the old Irish shape', 'ok IE8Z49289F', Told(Vat, 'IE8Z49289F'));
  AssertEquals('ok SE556188840401', Told(Vat, 'SE556188840401'));
  AssertEquals('ok CY01273687B', Told(Vat, 'CY01273687B'));
  AssertEquals('ok CZ41245989', Told(Vat, 'CZ41245989'));
  AssertEquals('ok BG988152301', Told(Vat, 'BG988152301'));
  AssertEquals('ok LT246960532018', Told(Vat, 'LT246960532018'));
  AssertEquals('ok LV60361559694', Told(Vat, 'LV60361559694'));
  AssertEquals('ok RO78', Told(Vat, 'RO78'));
  AssertEquals('ok SK7785019693', Told(Vat, 'SK7785019693'));
  AssertEquals('ok XI110305878', Told(Vat, 'XI110305878'));
  AssertEquals('ok XIGD001', Told(Vat, 'XIGD001'));
  AssertEquals('ok XIHA500', Told(Vat, 'XIHA500'));
  AssertEquals('the Dutch numbers given since 2020 leave 1 modulo 97', 'ok NL004495445B02', Told(Vat, 'NL004495445B02'));
  AllTold(Vat, FaultCheckDigit, 'FR41303265045|ESB58378432|IE6388047W|SE556188840501|CY01273687C|XIHA001|XIGD500|NL000000000B01|NL004495445B00|RO07|CY12273687B');
  AssertEquals('I and O are not in the French key', FaultCheckDigit, Told(Vat, 'FRIO303265045'));
  AllTold(Vat, FaultFormat, 'NL004495445A01|NL004495445B1|FR4030326504|ES158378431A1|IE638804V|SE55618884040|CY012736871|CZ4124598|RO7|RO12345678901|SK778501969|XIGD01|DE13669597|DE1366959766|ATX13585627|AT13585627');
  AssertTrue(Vat.HasCountry('it'));
  AssertTrue(Vat.HasCountry('EL'));
  AssertTrue(Vat.HasCountry('XI'));
  AssertFalse(Vat.HasCountry('GR'));
  AssertFalse(Vat.HasCountry('GB'));
  AssertFalse(Vat.HasCountry('CH'));
  AssertFalse(Vat.HasCountry('I'));
  AssertFalse(Vat.HasCountry('IT:'));
end;

procedure TLocalTests.TestEuVatWriting;
var
  Vat: TEuVatValidator;
begin
  Vat := EuVatValidator();
  AllTold(Vat, 'ok IT00743110157', 'IT00743110157|it00743110157| IT 0074 3110 157 |IT-00743110157|IT.007.431.101.57');
  AllTold(Vat, 'ok NL004495445B01', 'nl 0044.95.445.B01|NL-004495445-B01');
  AllTold(Vat, FaultCountry, '00743110157|GB980780684|GR094259216|CH123456789|US12|1T00743110157|I');
  AllTold(Vat, FaultFormat, 'IT 0074/3110/157|IT00743110157!|IT--00743110157|IT|IT007431101570|ITÀ0743110157');
  AssertEquals(FaultEmpty, Told(Vat, ' '));
  AssertEquals('', Vat.DefaultCountry);
end;

procedure TLocalTests.TestEuVatWithoutTheCountry;
var
  Italian: TEuVatValidator;
  Refused: Boolean;
begin
  Italian := EuVatItalianValidator();
  AssertEquals('IT', Italian.DefaultCountry);
  AssertEquals('ok IT00743110157', Told(Italian, '00743110157'));
  AssertEquals('ok IT00743110157', Told(Italian, 'IT00743110157'));
  AssertEquals(FaultCheckDigit, Told(Italian, '00743110158'));
  AssertEquals('another country says so', 'ok DE136695976', Told(Italian, 'DE136695976'));
  AssertEquals('nine digits are not an Italian number', FaultCountry, Told(Italian, '136695976'));
  Refused := False;
  try
    TEuVatValidator.Create('CH');
  except
    on Problem: Exception do
      Refused := True;
  end;
  AssertTrue(Refused);
end;

procedure TLocalTests.TestPhone;
var
  Phone: TPhoneValidator;
begin
  Phone := PhoneValidator();
  AssertEquals('phone', Phone.Name);
  AllTold(Phone, 'ok +390612345678', '+390612345678|+39 06 1234 5678| +39 06-1234.5678 |+39 (06) 12345678|+39/06/12345678|0039 06 1234 5678|00390612345678');
  AssertEquals('ok +14155550132', Told(Phone, '+1 (415) 555-0132'));
  AssertEquals('ok +12345678', Told(Phone, '+12345678'));
  AssertEquals('ok +123456789012345', Told(Phone, '+123456789012345'));
  AllTold(Phone, FaultLength, '+1234567|+1234567890123456|+39 06|0039 1');
  AllTold(Phone, FaultCountry, '06 1234 5678|3331234567|+0 612345678|0000612345678|00 0612345678');
  AllTold(Phone, FaultFormat, '+39 06 1234 567a|++390612345678|+39 06 1234 5678 int. 3|+39 (06 12345678|+39 06) 12345678|+39 )06( 12345678|+|()|39+0612345678|+39 06 1234 5678#|tel +390612345678|+39,0612345678');
  AssertEquals(FaultEmpty, Told(Phone, ''));
  AssertEquals('', Phone.DefaultPrefix);
end;

procedure TLocalTests.TestPhoneWithoutThePrefix;
var
  Italian: TPhoneValidator;
  Refused: Boolean;
begin
  Italian := ItalianPhoneValidator();
  AssertEquals('39', Italian.DefaultPrefix);
  AssertEquals('the zero of a land line stays', 'ok +390612345678', Told(Italian, '06 1234 5678'));
  AssertEquals('ok +393331234567', Told(Italian, '333 1234567'));
  AssertEquals('ok +393331234567', Told(Italian, '+39 333 1234567'));
  AssertEquals('ok +393331234567', Told(Italian, '0039 333 1234567'));
  AssertEquals('ok +4915112345678', Told(Italian, '+49 151 12345678'));
  AssertEquals(FaultLength, Told(Italian, '112'));
  AssertEquals(FaultLength, Told(Italian, '06 12345678901234'));
  Refused := False;
  try
    TPhoneValidator.Create('039');
  except
    on Problem: Exception do
      Refused := True;
  end;
  AssertTrue(Refused);
  Refused := False;
  try
    TPhoneValidator.Create('+39');
  except
    on Problem: Exception do
      Refused := True;
  end;
  AssertTrue(Refused);
end;

type
  TLocalWorker = class(TThread)
  public
    Wrong: Int;
    procedure Execute; override;
  end;

procedure TLocalWorker.Execute;
var
  Turn: Int;
  Value: string;
begin
  Wrong := 0;
  for Turn := 1 to 2000 do
  begin
    if (ItalianTaxCodeValidator().Validate('rssmra85t10a562s', Value) <> FaultNone) or (Value <> 'RSSMRA85T10A562S') then
      Wrong := Wrong + 1;
    if ItalianVatValidator().Check('00743110158') <> FaultCheckDigit then
      Wrong := Wrong + 1;
    if (EuVatValidator().Validate('nl 0044.95.445.B01', Value) <> FaultNone) or (Value <> 'NL004495445B01') then
      Wrong := Wrong + 1;
    if EuVatValidator().Check('DE415334681') <> FaultCheckDigit then
      Wrong := Wrong + 1;
    if (ItalianPhoneValidator().Validate('06 1234 5678', Value) <> FaultNone) or (Value <> '+390612345678') then
      Wrong := Wrong + 1;
  end;
end;

procedure TLocalTests.TestSharedBetweenThreads;
var
  Workers: TList<TLocalWorker>;
  Worker: TLocalWorker;
  Index, Wrong: Int;
begin
  Workers := TList<TLocalWorker>.Create();
  for Index := 1 to 8 do
  begin
    Worker := TLocalWorker.Create(True);
    Workers.Add(Worker);
    Worker.Start();
  end;
  Wrong := 0;
  for Index := 0 to Workers.Count - 1 do
  begin
    Workers[Index].WaitFor();
    Wrong := Wrong + Workers[Index].Wrong;
  end;
  AssertEquals(0, Wrong);
end;

initialization
  RegisterTest(TLocalTests);

end.
