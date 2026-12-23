# validator

Validation routines for programs written in [Blaise](https://github.com/graemeg/blaise), on the model of
[Apache Commons Validator](https://commons.apache.org/proper/commons-validator/) (its `routines` package):
the list of routines and their test cases come from there, the code does not. It is not an official
Blaise library.

It is being built for [Pascal Server Pages](https://github.com/francescotinti/pascal-server-pages).
MIT licence. No dependencies besides Blaise's standard library.

**Work in progress.** What is here today: check digits and codes (product numbers, ISBN, ISSN, ISIN,
IBAN, payment cards). Network names (addresses, domains, e-mail, URLs), numbers and dates come next.

## A validator

Every validator is a `TValidator` (`validator.core`): it takes the text as a person wrote it and answers
with a **fault**, `''` when the text is right, otherwise a short code that never changes, for the
program to turn into a message in its own language. When the text is right it also gives the value in
its canonical form (no separators, capitals): the one to keep.

```pascal
uses
  validator.core, validator.iban;

var
  Fault, Value: string;
begin
  Fault := IbanValidator().Validate('it60 x054 2811 1010 0000 0123 456', Value);
  if Fault = FaultNone then
    WriteLn(Value)                                     { IT60X0542811101000000123456 }
  else
    WriteLn(IbanValidator().Name, '.', Fault);         { iban.checkdigit, iban.country... }
  if IbanValidator().IsValid('BE68 5390 0754 7034') then
    WriteLn('right');
end.
```

| Fault | Meaning |
|---|---|
| `empty` | nothing to check (whether a value is required is not the validator's business) |
| `format` | a character that cannot be there, a separator in the wrong place |
| `length` | too short or too long |
| `checkdigit` | the check digit does not agree with the rest: a typing mistake |
| `country` | a country that does not exist or does not have this kind of code |
| `brand` | a payment card of a brand that is not accepted |

| Validator | Shared instance | Accepts | Value |
|---|---|---|---|
| `TCodeValidator` (`validator.code`) | `Ean13Validator()`, `Ean8Validator()`, `UpcAValidator()` | digits | the same |
| `TIsbnValidator` (`validator.isbn`) | `IsbnValidator()` | ten or thirteen characters, with one space or dash between the parts | thirteen digits (`Create(False)` keeps ten as ten) |
| `TIssnValidator` | `IssnValidator()` | `0317-8471`, `03178471`, `ISSN 0317-8471` | eight characters |
| `TIsinValidator` (`validator.isin`) | `IsinValidator()`, `IsinCountryValidator()` | twelve characters; the second wants a known country | capitals |
| `TIbanValidator` (`validator.iban`) | `IbanValidator()` | 89 countries, each with its length and shape; one space between the groups | no spaces, capitals |
| `TCreditCardValidator` (`validator.creditcard`) | `CreditCardValidator()` | amex, visa, mastercard, discover, diners, jcb; one space or dash between the groups | digits |

Also there: `IbanValidator().Printed(text)` (groups of four), `LengthOf('IT')`; `IsbnValidator().ConvertToIsbn13`;
`IssnValidator().ConvertToEan13` and `ExtractFromEan13`; `CreditCardValidator().BrandOf(digits)`;
`TCreditCardValidator.Create('visa mastercard')` for some brands only, `Create(CardAnyBrand)` for the
check digit alone; `IsCountryCode('IT')` (`validator.country`, ISO 3166-1).

A code of your own is a `TCodeValidator`: a regular expression of Blaise's `Text.Regex` that the whole
text must match (what its groups catch is the code: that is how separators go away), a length, a check
digit. A pattern that costs too much on a text refuses the text instead of keeping the program busy.

```pascal
Order := TCodeValidator.Create('order', '([A-Z]{2})-(\d{6})', 8, 8, nil);
Order.Validate(' AB-123456 ', Value);                  { '' and AB123456 }
```

A card number that is right is a number written right: nothing says that the card exists. The table
of the IBAN countries is the SWIFT registry as listed by Apache Commons Validator on 2026-12-23.

## Check digits

`validator.checkdigit`: a `TCheckDigit` says whether a whole code is right and computes the check
digit of a code that does not have it yet.

```pascal
uses
  validator.checkdigit;

var
  Digit: string;
begin
  if LuhnCheckDigit().IsValid('4417123456789113') then
    WriteLn('right');
  if Ean13CheckDigit().Calculate('978007212951', Digit) then
    WriteLn(Digit);                                   { 9 }
end.
```

| Routine | Shared instance | Used by |
|---|---|---|
| `TLuhnCheckDigit` | `LuhnCheckDigit()` | payment cards, IMEI |
| `TEan13CheckDigit` | `Ean13CheckDigit()` | EAN, UPC, ISBN-13 |
| `TIsbn10CheckDigit`, `TIsbnCheckDigit` | `Isbn10CheckDigit()`, `IsbnCheckDigit()` | ISBN of ten characters, of either length |
| `TIssnCheckDigit` | `IssnCheckDigit()` | ISSN |
| `TIsinCheckDigit` | `IsinCheckDigit()` | ISIN |
| `TIbanCheckDigit` | `IbanCheckDigit()` | IBAN (both check digits) |
| `TAbaCheckDigit`, `TCusipCheckDigit`, `TSedolCheckDigit` | `AbaCheckDigit()`… | bank and security numbers |
| `TVerhoeffCheckDigit` | `VerhoeffCheckDigit()` | digits of any length |

A routine takes the code as it is: no spaces, no dashes (the validators above take them away). Nothing raises: a code that cannot be checked is wrong, and `Calculate` answers `False`.

Your own routine: a class from `TModulusCheckDigit` (a weight for each position, a modulus) or from
`TCheckDigit`.

The shared instances keep nothing between two calls: any number of threads can use them.

## Building

    PASBUILD=/path/to/pasbuild BLAISE=/path/to/blaise ./build.sh      # expected: OK (27 tests)
