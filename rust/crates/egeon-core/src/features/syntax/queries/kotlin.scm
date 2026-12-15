; Consulta própria (decisão 96): o tree-sitter-kotlin-ng não traz
; highlights.scm. O padrão de baixo vence o de cima no mesmo nó.

(identifier) @variable
((identifier) @constant
 (#match? @constant "^_*[A-Z][A-Z\\d_]+$"))

(line_comment) @comment
(block_comment) @comment
(shebang) @comment

[(string_literal) (multiline_string_literal) (character_literal)] @string
(escape_sequence) @string.escape
(interpolation "$" @punctuation.special)
(interpolation "${" @punctuation.special)

[(number_literal) (float_literal)] @number

(label) @label
(annotation) @attribute

(package_header (qualified_identifier) @module)
(import (qualified_identifier) @module)

(user_type (identifier) @type)
(type_parameter (identifier) @type)
(class_declaration name: (identifier) @type)
(object_declaration name: (identifier) @type)
(type_alias type: (identifier) @type)
(enum_entry (identifier) @constant)

(parameter (identifier) @variable.parameter)
(class_parameter (identifier) @variable.parameter)

(navigation_expression (identifier) @property .)
(call_expression (identifier) @function.call)
(call_expression (navigation_expression (identifier) @function.call .))
(function_declaration name: (identifier) @function)

[(this_expression) (super_expression)] @variable.builtin

[
  "abstract" "actual" "annotation" "as" "as?" "by" "catch" "class" "companion"
  "const" "constructor" "crossinline" "data" "delegate" "do" "dynamic" "else"
  "enum" "expect" "external" "field" "file" "final" "finally" "for" "fun"
  "get" "if" "import" "in" "infix" "init" "inline" "inner" "interface"
  "internal" "is" "lateinit" "noinline" "object" "open" "operator" "out"
  "override" "package" "param" "private" "property" "protected" "public"
  "receiver" "return" "return@" "sealed" "set" "setparam" "suspend" "tailrec"
  "throw" "try" "typealias" "val" "value" "var" "vararg" "when" "where" "while"
  "!in" "!is"
] @keyword

[
  "!" "!!" "!=" "!==" "%" "%=" "&&" "*" "*=" "+" "++" "+=" "-" "--" "-="
  "->" ".." "..<" "/" "/=" "<" "<=" "=" "==" "===" ">" ">=" "?:" "||"
] @operator

["(" ")" "[" "]" "{" "}"] @punctuation.bracket
["," ";" ":" "." "::" "?."] @punctuation.delimiter
