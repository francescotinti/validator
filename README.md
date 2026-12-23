# validator

Validation routines for programs written in [Blaise](https://github.com/graemeg/blaise), on the model of
[Apache Commons Validator](https://commons.apache.org/proper/commons-validator/) (its `routines` package):
the list of routines and their test cases come from there, the code does not. It is not an official
Blaise library.

It is being built for [Pascal Server Pages](https://github.com/francescotinti/pascal-server-pages).
MIT licence. No dependencies besides Blaise's standard library.

**Work in progress.** What is here today: check digits. Codes (ISBN, IBAN, payment cards), network
names (addresses, domains, e-mail, URLs), numbers and dates come next.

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

A routine takes the code as it is: no spaces, no dashes (the validators of the codes will take them
away). Nothing raises: a code that cannot be checked is wrong, and `Calculate` answers `False`.

Your own routine: a class from `TModulusCheckDigit` (a weight for each position, a modulus) or from
`TCheckDigit`.

The shared instances keep nothing between two calls: any number of threads can use them.

## Building

    PASBUILD=/path/to/pasbuild BLAISE=/path/to/blaise ./build.sh      # expected: OK (13 tests)
