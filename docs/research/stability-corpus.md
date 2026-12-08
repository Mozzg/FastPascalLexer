# Stability corpus: open-source Delphi code bases

Research for ticket [#6](https://github.com/Mozzg/FastPascalLexer/issues/6) (map [#5](https://github.com/Mozzg/FastPascalLexer/issues/5)).
Date: 2026-12-05. Facts come from the projects' own repositories (GitHub / Bitbucket API: tags, releases, commit SHAs,
license files, file headers, package folders) and from a probe run of this repository's lexer and parser
(commit `59613b3`) over shallow clones of every candidate.

## Recommendation

Five code bases, pinned to a release tag (commit SHA is the pin; the tag is only a label). Together with the Delphi 11
sources (2123 `.pas`, 109 MB, already installed) they give ~1290 more units, ~57 MB, ~1.8 M lines.

| # | Code base | Pin (tag / commit) | License | Corpus folders | Units / MB / lines | Why |
|---|---|---|---|---|---|---|
| 1 | [mORMot2](https://github.com/synopse/mORMot2) | `2.4-stable` / `6dbdf7453e7656c62a2a555c8ff838feabc9c565` (2026-01-12) | MPL 1.1 / GPL 2.0 / LGPL 2.1 tri-license (`LICENCE.md`) | `src` | 129 / 16.5 / 483 k | Largest modern code base; FPC-first conditional code (`{$ifdef FPC}...{$else}`), FPC-isms in live first branches (`constref`, `nostackframe`, `public name`, `cvar`, `raise ... at a, b`), heavy inline asm (274 `asm` blocks), `{$I}` used as an expression, very large units (up to ~10 k lines), inline vars and `for var` |
| 2 | [JCL](https://github.com/project-jedi/jcl) | `JCL-2.8-Build9330` / `1e0df25bbe8e41e9f4704635d35777d235f98a97` (2025-09-16) | MPL 1.1 (`readme.md`, unit headers) | `jcl/source` | 149 / 13.3 / 430 k | Heaviest conditional compilation (~15.5 k `{$IF...}` in the repo), Win32/Win64 dual code (`{$IFDEF CPU32}...{$ENDIF}{$IFDEF CPU64}...`), 174 `asm` blocks, 20+ years of old syntax; packages up to `d29` (Delphi 12) and `d37` (Delphi 13) |
| 3 | [JVCL](https://github.com/project-jedi/jvcl) | `JVCL3_50` / `a8796c9b5948389cbd0acff548c0f7cae689bc9f` (2025-09-16) | MPL 1.1 (`LICENSE.md`) | `jvcl/run`, `jvcl/design`, `jvcl/common` | 809 / 22.2 / 749 k | Biggest volume of ordinary VCL component code, old coding styles, OLE automation (named Variant arguments), Delphi version ladders in `{$IFDEF DELPHIxx}`; needs JCL's include files only for compiling, not for parsing |
| 4 | [Spring4D](https://bitbucket.org/sglienke/spring4d) (Bitbucket; the GitHub repo `spring4d/spring4d` is only a Delphinus stub) | `2.0.3` / `c071569078e709ea43d9ad4aed42d9990dbe2c5a` (2026-09-02) | Apache 2.0 (`License.txt`, unit headers) | `Source` | 176 / 3.5 / 111 k | Generics-heavy (~1500 generic type uses), class operators, `&&op_` identifiers, attributes, interfaces, records with methods; packages up to Delphi 13 |
| 5 | [Virtual-TreeView](https://github.com/JAM-Software/Virtual-TreeView) | `V8.5` / `eb27351b454ce330007d6c80f13250aa7e939918` (2026-10-02) | MPL 1.1 / LGPL 2.1 with static linking exception (`README.md`) | `Source` | 25 / 1.7 / 46 k | Small, current third-party VCL style (inline vars, `for var`, class helpers), VCL/FMX split by `{$IFDEF VT_FMX}`; quick smoke set; the benchmark already uses its 5.3.0 `VirtualTrees.pas` |

Alternate for #5: [OmniThreadLibrary](https://github.com/gabr42/OmniThreadLibrary) `release-3.09` /
`54c39d8e5951f46e14b989043a211d147011f0e2` (BSD, 138 units, 2.4 MB): anonymous methods (82 sites) and generics;
exclude its `bag of stuff` folder (contains non-compiling sketches, e.g. `FDriver.Read(howmuch?, whattodo?)`).

## Probe results (lexer + parser at `59613b3`, all `.pas` of each clone)

Lexing: `SetData` + `NextToken` to EOF, then the bracket and conditional counters must be zero. Parsing: `TPasParser.ParseFile`.

| Code base | `.pas` | Lexer fails | Parser fails | Fails in the recommended folders |
|---|---|---|---|---|
| mORMot2 | 389 | 0 | 31 | `src`: 28 |
| JCL | 399 | 0 | 18 | `jcl/source`: 13 |
| JVCL | 4669 | 6 | 249 | `run` 9 (1 lexer), `design` 1, `common` 0 |
| Spring4D | 362 | 0 | 4 | `Source`: 3 |
| Virtual-TreeView | 68 | 0 | 2 | `Source`: 2 |
| OmniThreadLibrary | 138 | 0 | 1 | (the `bag of stuff` sketch) |
| Indy | 527 | 4 | 26 | - |
| SynEdit | 145 | 0 | 1 | - |
| DUnitX | 111 | 0 | 1 | - |
| Synapse | 37 | 0 | 2 | - |
| DelphiAST | 54 | 0 | 7 | - |

No crash (access violation, non-parser exception) and no hang in ~7 000 files.

### Classification of the failures (sampled)

1. **First-branch rule** (known limit, `docs/agents/parser.md`) - the large majority:
   mutually exclusive blocks such as `{$IFDEF CPU32}...{$ENDIF}{$IFDEF CPU64}...{$ENDIF}` (JCL `JclRTTI`, `JclDebug`,
   `JclLogic`), `{$IFDEF MSWINDOWS}...{$IFDEF UNIX}` (`JclFileUtils`), version ladders
   `{$IFDEF DELPHI37} 37 {$ENDIF} {$IFDEF DELPHI29} 29 {$ENDIF}` (JVCL `JvPluginWizard`), the first branch being the
   FMX one (VT `VirtualTrees.pas:75`), FPC-first branches (mORMot `{$ifdef FPC_HAS_CONSTREF}constref{$else}const{$endif}`,
   `nostackframe`, `public name`, `raise ... at a, b`), Indy `{$IFDEF HAS_DEPRECATED}...deprecated`.
2. **`{$I}` not expanded** (known limit): mORMot `SYNOPSE_FRAMEWORK_VERSION = {$I ..\mormot.commit.inc};`, Synapse
   `synsock.pas` (the unit body is in include files).
3. **Dead text in a dead branch**: JCL `JclStrings` (`Implement case map initialization here`), JVCL `JvGnugettext`
   (Kylix-only string), Synapse `pingsend` (`Sorry, ...`), JCL template files with `%` placeholders.
4. **Real parser gaps (valid Delphi 11, verified with dcc32 35.0):**
   - `&&` escaped identifiers: `class function &&op_Equality(const A, B: TRec): Boolean; static;`
     (Spring4D `Spring.pas:129`, `Spring.Mocking.Matching.pas:112`). dcc32 compiles it, and it really defines the `=`
     operator of the record.
   - Named arguments of Variant (OLE automation) calls: `lTable.AutoFormat(Format := WordFormat);`
     (JVCL `JvDBGridExport.pas:490`, `JvgExportComponents.pas:375`).
   - Checked and rejected: `external ... name 'X';;` (JVCL `JvSetupApi.pas:8652`) is E2029 in dcc32, so it is dead code.
5. **Lexer failures** (6 JVCL, 4 Indy): unbalanced brackets or `{$ELSE}` counter mismatches, e.g. Indy
   `IdStackWindows.pas` (already known), `IdStackLinux.pas`, `IdStackDotNet.pas`, `IdAboutDotNET.pas` (Kylix / .NET
   code), JVCL `JvInspXVCL.pas`, `HtmlHlp.pas`, `DirectXGraphics.pas`. Not classified further; to be done in the
   stability pass.

The corpus is therefore mainly a **robustness** corpus (no crash, no hang, only proper errors) plus a source of parser
gaps. Most failures come from the first-branch rule; a "parse rate" target needs either define sets per code base
(future parser feature) or an **expected-failures baseline** (see below).

## Candidates not recommended

| Code base | Pin seen | License | Size | Reason |
|---|---|---|---|---|
| [Indy](https://github.com/IndySockets/Indy) | `Indy-10.6.3.15` / `63e1a09f65fe` | Indy modified BSD or MPL 1.1 (`LICENSE.md`, `LICENSE-IndyBSD`) | 527 `.pas`, 9.4 MB | Indy10 is already in the Delphi 11 sources (322 `.pas`). Its extra .NET / Kylix units are useful only as negative lexer input. Repo also ships `.exe` files. |
| [DUnitX](https://github.com/VSoftTechnologies/DUnitX) | `v2.0.1` / `c5989ff85dd1` | Apache 2.0 | 111 `.pas`, 1.3 MB | Already in the Delphi 11 sources (`source\DunitX`). |
| [DelphiAST](https://github.com/RomanYankovsky/DelphiAST) | no tags, `master` `38402535ad60` | MPL 2.0 | 54 `.pas`, 0.3 MB | Too small as a corpus; but its `Test/Snippets` are a ready list of edge cases. Several are **Delphi 12/13 syntax** outside Delphi 11 scope: multiline strings `'''` (lexed as `tkUnterminatedString`), ternary `if ... then ... else` expression, `is not` / `not in`, `noreturn`. Useful seeds for fuzzing and for a later Delphi 12+ decision. |
| [Synapse](https://github.com/geby/synapse) | `Release.40` / `3026ab2ade62` | modified BSD (unit headers; no license file) | 37 `.pas`, 1.1 MB | Small; FPC / Kylix conditionals already covered by mORMot2. |
| [SynEdit (TurboPack)](https://github.com/TurboPack/SynEdit) | `20025.08.24` / `5659ac656776` | MPL 1.1 / LGPL 2.1 | 145 `.pas`, 3.5 MB | Ordinary modern VCL code, 1 failure; little beyond VT. Good second smoke set. |
| [Graphics32](https://github.com/graphics32/graphics32) | no GitHub release; tags up to `Graphics32_3.1`; would pin a `master` commit | MPL 1.1 / LGPL 2.1 | 289 `.pas`, 7.5 MB | Not probed; asm and FPC conditionals overlap with JCL / mORMot2. |
| [PascalScript](https://github.com/remobjects/pascalscript) | no tags | (custom, `NOASSERTION`) | 99 `.pas`, 2.6 MB | No pinned release; old style overlaps with JCL. |

## Fetching a pinned version without storing it in the repository

Verified on GitHub and on Bitbucket: fetching a single commit by SHA, without history and with only the needed
folders.

```
git init <dir>
git -C <dir> remote add origin <url>
git -C <dir> fetch --depth 1 --filter=blob:none origin <sha>
git -C <dir> sparse-checkout set <folder> [<folder>...]
git -C <dir> checkout FETCH_HEAD
```

Spring4D `Source` this way: 176 units, `.git` 1.1 MB. Full shallow clones for comparison (working tree without
`.git`): JCL 54 MB, mORMot2 32 MB, Spring4D 19 MB, VT 19 MB, JVCL 245 MB - so sparse checkout matters, above all for
JVCL.

Proposed shape (for the stability-pass tickets, not done here):

- A small manifest in the repository (e.g. `Corpus/corpus.txt`: name, URL, SHA, folders) and a script
  `corpus.cmd` (cmd / PowerShell; no Python on the developer machine) that fetches every entry into a folder outside
  the repository (`CORPUS_DIR`, default e.g. `%LOCALAPPDATA%\FastPascalLexer\Corpus`), skips entries whose `HEAD`
  already equals the SHA, and never touches `UnitTests/TestData`.
- A console runner (lexer pass with the counter check, then `TPasParser.ParseFile`) that reports per code base and
  compares with an **expected-failures baseline** file in the repository (file + first error line), so a run reports
  only new failures and fixed ones. A scratch version of such a runner (~70 lines, `dcc32` with `-U..\Source`) was used
  for the probe above.
- The Delphi 11 sources stay a local, non-fetched corpus (`$(BDS)\source`).
- Licenses: the corpus is only read locally and never redistributed, so MPL / GPL / LGPL / Apache / BSD terms do not
  affect this repository. Copy a file from a corpus into `UnitTests/TestData` only with its license header kept
  (as already done for `VirtualTrees.pas` 5.3.0, which is downloaded, not stored).
