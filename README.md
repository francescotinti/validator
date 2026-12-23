# validator

Validation routines for programs written in [Blaise](https://github.com/graemeg/blaise), on the model of
[Apache Commons Validator](https://commons.apache.org/proper/commons-validator/) (its `routines` package):
the list of routines and the design come from there, and the code is written anew, with one exception:
the table of the IBAN countries was derived by a script from theirs (see [Sources](#sources)). It is
not an official Blaise library.

It is being built for [Pascal Server Pages](https://github.com/francescotinti/pascal-server-pages).
MIT licence. No dependencies besides Blaise's standard library.

**Work in progress.** What is here today: check digits, codes (product numbers, ISBN, ISSN, ISIN, IBAN,
payment cards) and network names (IP addresses, domains, e-mail, URLs). Numbers and dates come next.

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
- The top-level domains are the list of [IANA](https://data.iana.org/TLD/tlds-alpha-by-domain.txt); the
  countries are `iso3166.tab` of the tz database (public domain).

## Building

    PASBUILD=/path/to/pasbuild BLAISE=/path/to/blaise ./build.sh      # expected: OK (42 tests)
