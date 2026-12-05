# FastPascalLexer

A fast lexer and a layout-preserving parser of Delphi 11 source code, and a code style check of Delphi units built on
them.

## Language

### Delphi code

**Unit**:
One Delphi source file of any kind: a unit proper, a program, a library or a package.
_Avoid_: module, source file

**Routine**:
A procedure, function, constructor, destructor or operator: a standalone routine, a method or a nested routine.
_Avoid_: subroutine, method (for all routines)

**Routine header**:
The part of a routine from its first word up to the end of its directives, without its local declarations and body.
_Avoid_: heading, signature

### Lexical elements

**Keyword**:
Any word that the lexer recognizes by name: a reserved word, a directive or a well-known routine such as Exit or Halt.

**Reserved word**:
A keyword that can never be an identifier (begin, end, class).

**Directive**:
A word that has a special meaning only in a routine header or a property declaration (overload, stdcall, read,
write); elsewhere it is an identifier.
_Avoid_: directive for a compiler directive

**Compiler directive**:
An instruction to the compiler in a comment that starts with a dollar sign: {$...} or (*$...*); it is one token even
when it spans several lines.
_Avoid_: directive

**Comment**:
A whole comment: from {, (* or // up to its end, over any number of lines.

**Comment token**:
A part of a comment within one line, or an end of line inside a comment; a comment spanning several lines consists of
several comment tokens.

**Line break**:
One end of line outside comments: CR, LF or CRLF.
_Avoid_: CRLF, new line

**Space**:
A run of spaces, tabs and other control characters within one line.
_Avoid_: whitespace token

**Character code**:
A character given by its number: #65 or #$0416.
_Avoid_: ASCII char

**Asm block**:
The code from asm up to its end, written in the built-in assembler.

**Unit end**:
The final end. of a unit, taken as one token.

### Tokens

**Source token**:
Any token of the source text, including compiler directives and the tokens of every branch.

**Parsed token**:
A source token of the parsed code: in the parsed branch of every conditional directive block around it and not a
compiler directive. A line that holds only compiler directives, tokens of other branches, spaces and comments has no
parsed tokens.

**Significant token**:
A token of the code itself, in any branch: not a space, a line break, a comment token or a compiler directive. The
parser works on the tokens that are both significant and parsed.
_Avoid_: code token

**Insignificant token**:
A space, a line break, a comment token or a compiler directive.
_Avoid_: junk, trivia

### Conditional compilation

**Conditional directive**:
A compiler directive of conditional compilation: {$IF}, {$IFDEF}, {$IFNDEF}, {$IFOPT}, {$ELSEIF}, {$ELSE}, {$ENDIF}
or {$IFEND}.

**Conditional directive block**:
The code from a conditional directive that opens a block ({$IF}, {$IFDEF}, {$IFNDEF}, {$IFOPT}) up to the
conditional directive that closes it ({$ENDIF} or {$IFEND}); blocks may be nested.
_Avoid_: conditional block

**Conditional directive level**:
The nesting depth of conditional directive blocks at a token: 0 outside all of them, 1 inside one block (its own
conditional directives included), 2 inside a block nested in another.
_Avoid_: conditional level

**Branch**:
A part of a conditional directive block between two of its conditional directives.

**Parsed branch**:
The first branch of a conditional directive block: it is taken as the compiled one, without evaluating any
condition.
_Avoid_: active branch, inactive branch

### Parsing

**Lexeme**:
A construct of the grammar found in the significant parsed tokens (a unit, a uses clause, a statement, an
expression); the lexemes of a source form a tree.
_Avoid_: node, syntax node

**Lexeme node**:
An element of the lexeme tree that represents one lexeme, or the class of such elements; "node" for short.
_Avoid_: syntax node

**Parsed state**:
The parser's record of one parsed token: its kind, text, position, layout and conditional context. All parsed states
are made after the whole source is lexed and before the grammar starts, and parsing does not change them: a parsed
state describes the token before it is parsed.
_Avoid_: parsed token (for the record)

### Layout

**Column**:
The position of a character in its line counted in characters: a tab is one character.

**Visual column**:
The position of a character in its line as it is displayed: tabs are expanded to the tab width.

**Indent**:
The leading whitespace of a line, counted in characters.

**Visual indent**:
The width of the indent as it is displayed: tabs are expanded to the tab width.

**Blank line**:
A line that holds only whitespace and is not inside a comment or a multi-line compiler directive.
_Avoid_: empty line

**Comment line**:
A line that holds comments and no code; a blank line inside a multi-line comment is a comment line too.

### Code style

**Catalog**:
The fixed list of all rules.
_Avoid_: rule set

**Rule**:
One entry of the catalog: one logical unit of a style (for example the spaces around one operator). Usually has its
own level; may have options or none. A rule without a level reports no issues and only holds options (for example the
tab width).
_Avoid_: setting, check

**Category**:
A named group of one or more rules.

**Option**:
One setting of a rule that has a value of a fixed kind.
_Avoid_: parameter, property

**Template**:
A named set of options shared by all rules of one kind.

**Level**:
How a rule is applied: off, hint, warning or error. Every issue of a rule is reported with the level of the rule.
_Avoid_: severity

**Profile**:
A full set of values for all rules of the catalog: their levels and option values.
_Avoid_: style settings, configuration

**Issue**:
One place in the source where the code breaks a rule.
_Avoid_: violation, error
