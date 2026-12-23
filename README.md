# validator

Validation routines for programs written in [Blaise](https://github.com/graemeg/blaise), on the model of
[Apache Commons Validator](https://commons.apache.org/proper/commons-validator/) (its `routines` package):
the list of routines and the design come from there, and the code is written anew, with one exception:
the table of the IBAN countries was derived by a script from theirs (see [Sources](#sources)). It is
not an official Blaise library.

It is being built for [Pascal Server Pages](https://github.com/francescotinti/pascal-server-pages).
MIT licence. No dependencies besides Blaise's standard library.

**Work in progress.** What is here today: check digits, codes (product numbers, ISBN, ISSN, ISIN, IBAN,
payment cards), network names (IP addresses, domains, e-mail, URLs), numbers, dates and times, texts with a
shape, Italian and European codes, telephone numbers.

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
| `local` | the part before the @ of an e-mail address |
| `host` | a host name that cannot be one |
| `tld` | a name whose last part is not a top-level domain in use |
| `scheme` | a URL without a scheme, or with one that is not accepted |
| `port` | a port that is not a number from 1 to 65535 |
| `min`, `max` | smaller than the smallest accepted value, larger than the largest |
| `fraction` | decimals where a whole number is wanted, or more decimals than accepted |
| `invalid` | written in the right shape, but it does not exist: the 31st of February, 25 o'clock |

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

A card number that is right is a number written right: nothing says that the card exists.

## Network names

| Validator | Shared instances | Accepts | Value |
|---|---|---|---|
| `TInetAddressValidator` (`validator.inet`) | `InetAddressValidator()`, `Inet4Validator()`, `Inet6Validator()` | `192.0.2.1`, `2001:db8::1`, `::ffff:192.0.2.1`; no zone, no prefix | IPv6 in small letters |
| `TDomainValidator` (`validator.domain`) | `DomainValidator()`, `LocalDomainValidator()` | `example.com`, `münchen.de`; the second also `localhost`, `server.lan` | ASCII, lowercase: `xn--mnchen-3ya.de` |
| `TEmailValidator` (`validator.email`) | `EmailValidator()`, `LocalEmailValidator()` | `Name.Surname+tag@Example.com` | the name as written, the domain as above |
| `TUrlValidator` (`validator.url`) | `UrlValidator()`, `LocalUrlValidator()` | `https://example.com:8443/path?query#fragment`, a host that is a name, an IPv4 address or `[IPv6]` | scheme and host lowered, the rest as written |

What they say is that a name is **written right**: not that the domain exists, that somebody reads
the mailbox or that the page answers. Nothing here opens a connection.

Choices worth knowing:

- **Top-level domains** come from the list of IANA, which is inside the library with its date
  (`TldListVersion` in `validator.tlds`; today 1 435 names). The list grows: `tools/tlds.py` rewrites
  the unit from a fresh copy, and `TDomainValidator.Create(False, True)` accepts a last label it does
  not know, as long as it is made of letters.
- **Letters outside ASCII** are accepted in domain names and turned into Punycode
  (`validator.punycode`, RFC 3492). Capitals are lowered for Latin, Greek and Cyrillic. It is the
  encoding, not the whole of IDNA: no normalisation of composed characters, no table of forbidden ones.
- **E-mail**: before the @, letters, digits and the signs of RFC 5322 in pieces divided by single dots.
  Not accepted, though the standards allow them: a part in quotes, letters outside ASCII before the @,
  an address in brackets after it.
- **URLs**: `http` and `https` unless you say otherwise (`TUrlValidator.Create('ftp sftp', nil)`). A name
  and a password before the host (`https://user:secret@host/`) are refused: it is how a link pretends to
  go elsewhere. `javascript:`, `data:` and `mailto:` are refused because they have no `://`.

## Numbers, dates, texts with a shape

These validators **convert** as well as check: the value of a right text is always in one plain form,
the one a program and a database read, however the person wrote it.

| Written | Validator | Value |
|---|---|---|
| `1.234.567` | `NewIntegerValidator(ItalianNumbers())` | `1234567` |
| `1.234,50` | `NewDecimalValidator(ItalianNumbers())` | `1234.50` |
| `12,5 %` | `NewPercentValidator(ItalianNumbers())` | `12.5` |
| `€ 1.234,50` | `NewCurrencyValidator(ItalianNumbers(), '€ EUR', 2)` | `1234.50` |
| `25/12/2026`, `5/3/2026` | `ItalianDateValidator()` | `2026-12-25`, `2026-03-05` |
| `2026-12-25` | `IsoDateValidator()` | `2026-12-25` |
| `8:05` | `TimeValidator()` | `08:05:00` |
| `25/12/2026 18:05` | `ItalianDateTimeValidator()` | `2026-12-25T18:05:00` |

**Numbers** (`validator.number`). Who calls says how numbers are written, with a `TNumberStyle`: nothing
is taken from the machine. `ItalianNumbers()` (`1.234,5`), `EnglishNumbers()` (`1,234.5`),
`PlainNumbers()` (`1234.5`), `EasyNumbers()` (comma or dot for the decimals, no thousands: what a form
that does not want to argue takes), or your own: `TNumberStyle.Create('.', '''')` for `1'234.5`.
Thousands separators, when written, must be in the right places (`12.34` is refused, not read as 1234).

`TIntegerValidator.Create(name, style, min, max)` and
`TDecimalValidator.Create(name, style, maxFraction, min, max, symbols)` take the limits; `Parse` gives the
`Int64`. A decimal is checked and compared as text and never becomes a binary fraction: `0,10` stays
`0.10`, of any length, and Blaise's `Numerics.Decimal` reads the value (`DecFromStr`).

**Dates and times** (`validator.date`). `TDateValidator.Create(name, pattern, min, max)`: `d dd M MM yyyy
H HH m mm s ss`, any other character for itself; one letter takes one or two digits, two letters want
two. A date that is written right and does not exist (`31/02/2026`, `29/02/2027`) is `invalid`, not
`format`. No names of months, no years of two digits, no time zones: nothing here looks at the clock.
`Parse` gives year, month, day, hour, minute, second as numbers.

**Texts with a shape** (`validator.regex`). `TRegexValidator.Create(name, pattern, caseSensitive,
stepLimit)`: the whole text must match; `Groups(text)` gives what the groups caught. A pattern can be
written so that some texts cost a time that doubles with every character; `Text.Regex` counts its steps
and past the limit (`RegexStepLimit`, 100 000) the text is refused. That protects from a text sent by a
stranger. A *pattern* sent by a stranger is another matter: do not compile one.

## Italy, the European Union, telephone numbers

| Written | Validator | Value |
|---|---|---|
| `rssmra85t10a562s` | `ItalianTaxCodeValidator()` | `RSSMRA85T10A562S` |
| `IT 0074 3110 157` | `ItalianVatValidator()` | `00743110157` |
| `20121` | `ItalianPostcodeValidator()` | `20121` |
| `nl 0044.95.445.B01` | `EuVatValidator()` | `NL004495445B01` |
| `00743110157` | `EuVatItalianValidator()` | `IT00743110157` |
| `+39 (06) 1234-5678` | `PhoneValidator()` | `+390612345678` |
| `06 1234 5678` | `ItalianPhoneValidator()` | `+390612345678` |

**Italy** (`validator.it`). The tax code (*codice fiscale*) of a person: shape, a day of birth that exists,
the check letter, and the codes where letters stand for digits because two people had the same one
(*omocodia*); the eleven digits of a company too (`ItalianPersonTaxCodeValidator()` refuses those). The
VAT number (*partita IVA*): eleven digits, the tax office, the check digit. The postcode: five digits
from 00010 to 98168. None of them says that the town, the company or the postcode exists.

**VAT numbers of the Union** (`validator.eu`), with the prefixes of VIES (`EL` for Greece, `XI` for
Northern Ireland). For all 27 countries and Northern Ireland it knows the shape of the number and computes
its check digits; where the number of a person holds a date of birth (Bulgaria, Czech Republic, Latvia,
Slovakia) the date must exist. Not accepted: the eleven-character numbers of the British government
offices (`GD8888…`, `HA8888…`). Whether a number is registered is a question for VIES, over the network:
nothing here asks it.

**Telephone numbers** (`validator.phone`): the international form, E.164. A plus or two zeros, the prefix
of the country, 8 to 15 digits in all; the value is the form to keep and to dial. It does not know which
prefixes exist nor how long the numbers of a country are. A number without the prefix is refused, unless
a default was given (`TPhoneValidator.Create('39')`): that is put in front of the number as it is, which
is right for Italy (the zero of a land line stays) and wrong where the first zero goes away from abroad.

Italian codes and VAT numbers were compared with
[python-stdnum](https://arthurdejong.org/python-stdnum/) on 210 000 generated numbers (for thirteen
countries 19 000 of them right, found by trying every check character): the same answer on every one.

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

## Sources

- [Apache Commons Validator](https://github.com/apache/commons-validator) (Apache License 2.0): the list of
  the routines and the design by classes. **The table of the IBAN countries** in `validator.iban`
  (country, length, shape: 89 rows) was derived by a script from the table in its `IBANValidator.java` as it
  was on 2026-12-23; that table follows the IBAN registry of SWIFT. Nothing else was taken from its source.
- The algorithms come from the standards (ISO 7064, ISO 13616, ISO 6166, RFC 3492, RFC 3986, RFC 4291,
  RFC 5322) and the right values of the tests were checked against a second implementation.
- [python-stdnum](https://arthurdejong.org/python-stdnum/), by Arthur de Jong and contributors (LGPL 2.1
  or later), was the second implementation for the
  Italian codes and the VAT numbers of the Union: it was run, not copied. Two things were learnt by reading
  it: the Maltese weights (`3 4 6 7 8 9 10 1`, modulus 37), which had been written wrong from memory, and
  the rules of Bulgaria, Cyprus, the Czech Republic, Spain, France, Ireland, Lithuania, Latvia, the
  Netherlands, Romania, Sweden, Slovakia and Northern Ireland (weights, moduli, which numbers hold a date
  of birth): the code here is written anew from those rules.
- The top-level domains are the list of [IANA](https://data.iana.org/TLD/tlds-alpha-by-domain.txt); the
  countries are `iso3166.tab` of the tz database (public domain).

## Building

    PASBUILD=/path/to/pasbuild BLAISE=/path/to/blaise ./build.sh      # expected: OK (71 tests)
