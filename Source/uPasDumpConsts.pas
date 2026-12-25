(*******************************************************************************
*  Copyright © 2026 Pervov Evgeny                                              *
*                                                                              *
*  Licensed under the Apache License, Version 2.0 (the "License");             *
*  you may not use this file except in compliance with the License.            *
*  You may obtain a copy of the License at                                     *
*                                                                              *
*      http://www.apache.org/licenses/LICENSE-2.0                              *
*                                                                              *
*  Unless required by applicable law or agreed to in writing, software         *
*  distributed under the License is distributed on an "AS IS" BASIS,           *
*  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.    *
*  See the License for the specific language governing permissions and         *
*  limitations under the License.                                              *
*                                                                              *
*  Author: Pervov Evgeny                                                       *
*  Created: 08.12.2026                                                         *
*  Classes: -                                                                  *
*  Description: Constants and texts of the PasDump console tool: exit codes,   *
*    command line switches, output formats and error messages.                 *
*  Version: 0.1                                                                *
*  Last modified: 08.12.2026                                                   *
*  Contributor(s):                                                             *
*    Pervov Evgeny <operationm@list.ru>                                        *
*******************************************************************************)

unit uPasDumpConsts;

interface

const
  // Process exit codes
  EXIT_CODE_SUCCESS = 0;
  EXIT_CODE_FILE_NOT_FOUND = 1;
  EXIT_CODE_INVALID_PARAMETER = 2;
  EXIT_CODE_INVALID_EXPRESSION = 3;
  EXIT_CODE_UNEXPECTED_ERROR = 4;

  // Command line switches, written after "-" or "/"
  SWITCH_PREFIXES = ['-', '/'];
  SWITCH_FRAGMENT_FILE = 'f';
  SWITCH_FRAGMENT = 's';
  SWITCH_SIGNIFICANT = 't';
  SWITCH_DIGEST = 'digest';
  SWITCH_HELP = 'help';
  SWITCH_HELP_SHORT = '?';

  // Extensions of the Pascal sources taken from a folder
  SOURCE_EXTENSIONS: array[0..3] of string = (
    '.pas',
    '.dpr',
    '.dpk',
    '.inc'
  );
  // Fragment files: a line ending with this character continues on the next line, a line starting with the comment
  // prefix is skipped
  FRAGMENT_CONTINUATION = '+';
  FRAGMENT_COMMENT_PREFIX = '//';

  // Delphi string expressions
  EXPRESSION_QUOTE = '''';
  EXPRESSION_CHAR_CODE = '#';
  EXPRESSION_HEX_PREFIX = '$';
  EXPRESSION_PLUS = '+';
  // The largest character code of a string expression
  EXPRESSION_MAX_CHAR_CODE = $FFFF;
  // Characters below this code are written as character codes in the output
  FIRST_PRINTABLE_CHAR = #32;

  // Output
  // Insignificant tokens are marked with -t, significant ones get the same indent
  MARK_INSIGNIFICANT = '~ ';
  MARK_SIGNIFICANT = '  ';
  // Source lines shown before and after the line of a lexer exception
  EXCEPTION_CONTEXT_LINES = 3;
  DIGEST_SEPARATOR = #9;
  TEXT_TOKEN_LINE = '%s %d:%d %s';
  TEXT_LITERAL_SEPARATOR = ', ';
  TEXT_LITERAL = '[%s]';
  TEXT_FRAGMENT_HEADER = '== %s: %s';
  TEXT_FRAGMENT_PARAMETER = '-s %d';
  TEXT_FRAGMENT_FILE_LINE = '%s:%d';
  TEXT_FILE_HEADER = '== %s';
  TEXT_GET_TOKENS = 'GetTokens: %s';
  TEXT_GET_SIGNIFICANT_TOKENS = 'GetSignificantTokens: %s';
  TEXT_EXCEPTION = '!! %s at %d:%d (token %s): %s';
  TEXT_EXCEPTION_DIGEST = '%s at %d:%d (token %s): %s';
  TEXT_SOURCE_LINE = '%6d | %s';
  TEXT_SOURCE_CARET = '       | %s^';
  TEXT_INVALID_FRAGMENT = '!! Invalid string expression at column %d: %s';
  TEXT_NO_INPUT = 'No input. Run with -help to see the supported parameters.';
  TEXT_ERROR = 'Error: %s';
  TEXT_UNEXPECTED_ERROR = 'Error: %s: %s';

  TEXT_USAGE = 'Usage: PasDump.exe [-t] [-digest] [-f <fragment file>]... [-s <expression>]... [<file or folder>]...'
      + sLineBreak + 'Prints the tokens of TPasLexer.NextToken for every input, in the order of the parameters.'
      + sLineBreak + '  -f <file>      Fragment file: one Delphi string expression per line (''a''#13#10''b'', '''' for a quote,'
      + sLineBreak + '                 #13 and #$0D codes, +); a line ending with + continues on the next line;'
      + sLineBreak + '                 empty lines and lines starting with // are skipped'
      + sLineBreak + '  -s <expr>      One fragment written as a Delphi string expression'
      + sLineBreak + '  <path>         Pascal source file, or folder searched recursively for *.pas, *.dpr, *.dpk, *.inc'
      + sLineBreak + '  -t             Also print the GetSignificantTokens literal and mark insignificant tokens with ~'
      + sLineBreak + '  -digest        Print one line per input instead: name, token count, MD5 of the token lines and'
      + sLineBreak + '                 the lexer exception, separated by tabs (used by lexer-compare.cmd)'
      + sLineBreak + '  -help, -?      Show this help'
      + sLineBreak + 'A fragment prints its token lines ("kind line:column ''text''") and the GetTokens literal,'
      + sLineBreak + 'a file prints its token lines only. A lexer exception is printed with the source around it.'
      + sLineBreak + 'The output is UTF-8.'
      + sLineBreak + 'Exit codes: 0 success, 1 input not found, 2 invalid parameter, 3 invalid string expression,'
      + sLineBreak + '4 unexpected error. A lexer exception is a result, not an error.';

  // Error messages
  EMESSAGE_UNKNOWN_SWITCH = 'Unknown command line parameter "%s". Run with -help to see the supported parameters.';
  EMESSAGE_MISSING_VALUE = 'Command line switch "%s" requires a value.';
  EMESSAGE_INPUT_NOT_FOUND = 'Input file or folder "%s" does not exist.';
  EMESSAGE_EMPTY_EXPRESSION = 'The string expression is empty.';
  EMESSAGE_UNTERMINATED_STRING = 'The quoted string is not closed.';
  EMESSAGE_INVALID_CHAR_CODE = 'A character code needs a decimal number or $ and a hexadecimal number up to $FFFF.';
  EMESSAGE_UNEXPECTED_CHAR = 'Unexpected character "%s", expected a quoted string, # or +.';
  EMESSAGE_MISSING_OPERAND = 'A quoted string or a character code is expected after +.';
  EMESSAGE_MISSING_LEFT_OPERAND = 'A quoted string or a character code is expected before +.';

implementation

end.
