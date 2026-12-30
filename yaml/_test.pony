use "pony_test"

actor \nodoc\ Main is TestList
  new create(env: Env) => PonyTest(env, this)
  new make() => None

  fun tag tests(test: PonyTest) =>
    test(_Scalars)
    test(_Collections)
    test(_Blocks)
    test(_Streams)
    test(_Aliases)
    test(_Keys)
    test(_Failures)
    test(_Strings)
    test(_Limits)
    test(_Syntax)
    test(_Validation)
    test(_BlockOutput)
    test(_BlockStream)
    test(_EscapedKeys)
    test(_Characters)
    test(_Marks)
    test(_ByteInput)
    test(_MalformedBytes)

class \nodoc\ iso _Scalars is UnitTest
  fun name(): String => "yaml/core"

  fun apply(h: TestHelper) ? =>
    let doc = Yaml.parse(
      "[yes, True, 'true', !!str 12, 0o10, ~, 1e2, 0xFF, .NaN, -.Inf, +42]")
      as YamlDocument
    let xs = (doc.root as YamlSequence).items
    let yes = xs(0)? as YamlScalar
    h.assert_eq[String]("tag:yaml.org,2002:str", yes.yaml_tag)
    h.assert_true((xs(1)? as YamlScalar).bool()?)
    h.assert_error({()? => (xs(2)? as YamlScalar).bool()? })
    h.assert_error({()? => (xs(3)? as YamlScalar).i64()? })
    h.assert_eq[I64](8, (xs(4)? as YamlScalar).i64()?)
    h.assert_true((xs(5)? as YamlScalar).is_null())
    h.assert_eq[F64](100, (xs(6)? as YamlScalar).f64()?)
    h.assert_eq[I64](255, (xs(7)? as YamlScalar).i64()?)
    h.assert_true((xs(8)? as YamlScalar).f64()?.nan())
    h.assert_true((xs(9)? as YamlScalar).f64()? < 0)
    h.assert_eq[I64](42, (xs(10)? as YamlScalar).i64()?)
    h.assert_error({()? => YamlScalar.plain("9223372036854775808").i64()? })
    h.assert_eq[I64](
      I64.min_value(),
      YamlScalar.plain("-9223372036854775808").i64()?)

class \nodoc\ iso _Collections is UnitTest
  fun name(): String => "yaml/collections"

  fun apply(h: TestHelper) ? =>
    let doc = Yaml.parse(
      "users:\n- name: A # first\n  roles: [admin, 'it''s me']\n- name: B\n")
      as YamlDocument
    let users = doc.lookup(doc.root as YamlMapping, "users")? as YamlSequence
    h.assert_eq[USize](2, users.items.size())
    let user = users.items(0)? as YamlMapping
    let roles = doc.lookup(user, "roles")? as YamlSequence
    h.assert_eq[String]("it's me", (roles.items(1)? as YamlScalar).text)
    h.assert_error({()? => doc.lookup(user, "missing")? })
    let json = Yaml.parse("{\"a\":[true,null,{}]}") as YamlDocument
    let values = json.lookup(json.root as YamlMapping, "a")? as YamlSequence
    h.assert_eq[USize](3, values.items.size())

class \nodoc\ iso _Blocks is UnitTest
  fun name(): String => "yaml/blocks"

  fun apply(h: TestHelper) ? =>
    let source = "- |-\n  a\n  b\n- >\n  a\n  b\n\n  c\n- |2+\n   x\n\n"
    let xs = ((Yaml.parse(source) as YamlDocument).root as YamlSequence).items
    h.assert_eq[String]("a\nb", (xs(0)? as YamlScalar).text)
    h.assert_eq[String]("a b\nc\n", (xs(1)? as YamlScalar).text)
    h.assert_eq[String](" x\n\n", (xs(2)? as YamlScalar).text)
    let literal = Yaml.parse("a: |\n  x\n   ") as YamlDocument
    let x = literal.lookup(literal.root as YamlMapping, "a")? as YamlScalar
    h.assert_eq[String]("x\n \n", x.text)

class \nodoc\ iso _Streams is UnitTest
  fun name(): String => "yaml/streams"

  fun apply(h: TestHelper) ? =>
    let empty = Yaml.parse_all("# empty") as Array[YamlDocument] val
    h.assert_eq[USize](0, empty.size())
    h.assert_eq[String]("", Yaml.emit_all(empty) as String)
    let source = "%YAML 1.2\n%TAG !p! tag:pony:\n--- !p!a%20b x\n...\n---\n"
    let docs = Yaml.parse_all(source) as Array[YamlDocument] val
    h.assert_eq[USize](2, docs.size())
    let text = Yaml.emit_all(docs) as String
    h.assert_true(text.at("--- "))
    h.assert_true(text.contains("\n--- "))
    let copy = Yaml.parse_all(text) as Array[YamlDocument] val
    h.assert_eq[String]("tag:pony:a b", (copy(0)?.root as YamlScalar).yaml_tag)
    h.assert_true((copy(1)?.root as YamlScalar).is_null())
    h.assert_eq[USize](1, (Yaml.parse(source) as YamlError).line)

class \nodoc\ iso _Aliases is UnitTest
  fun name(): String => "yaml/aliases"

  fun apply(h: TestHelper) ? =>
    let source = "&a [*a, &b x, {*b : 1}, *b, &b y, *b]"
    let first = Yaml.parse(source) as YamlDocument
    let doc = Yaml.parse(Yaml.emit(first) as String) as YamlDocument
    let xs = (doc.root as YamlSequence).items
    h.assert_true(doc.resolve(xs(0)?)? is doc.root)
    h.assert_true(doc.resolve(xs(3)?)? is xs(1)?)
    h.assert_true(doc.resolve(xs(5)?)? is xs(4)?)
    let value = doc.lookup(xs(2)? as YamlMapping, "x")? as YamlScalar
    h.assert_eq[I64](1, value.i64()?)
    let shared = Yaml.parse("a: &x 1\nb: *x") as YamlDocument
    let map = shared.root as YamlMapping
    h.assert_true(shared.lookup(map, "a")? is shared.lookup(map, "b")?)
    let e = Yaml.parse_all("--- &a x\n--- *a") as YamlError
    h.assert_eq[USize](2, e.line)
    h.assert_eq[USize](5, e.column)

class \nodoc\ iso _Keys is UnitTest
  fun name(): String => "yaml/keys"

  fun apply(h: TestHelper) ? =>
    let sources =
      [
      "{1: a, 0x1: b}"
      "{1.20: a, 12e-1: b}"
      "{null: a, ~: b}"
      "[&a x, {*a : 1, x: 2}]"
      "? {a: 1, b: 2}\n: a\n? {b: 2, a: 1}\n: b"
      "{[1, 2]: a, [1, 2]: b}"
      "{18446744073709551616: a, 0x10000000000000000: b}"
      ]
    for source in sources.values() do
      let e = Yaml.parse(source) as YamlError
      h.assert_eq[String]("Duplicate key", e.message)
    end
    let doc = Yaml.parse("{1: a, '1': b, [1]: c, {a: 2}: d}") as YamlDocument
    let copy = Yaml.parse(Yaml.emit(doc) as String) as YamlDocument
    h.assert_eq[USize](4, (copy.root as YamlMapping).pairs.size())
    let pairs = (copy.root as YamlMapping).pairs
    h.assert_eq[I64](1, (pairs(0)?._1 as YamlScalar).i64()?)
    h.assert_eq[String]("a", (pairs(0)?._2 as YamlScalar).text)
    let key = pairs(1)?._1 as YamlScalar
    h.assert_eq[String]("tag:yaml.org,2002:str", key.yaml_tag)
    h.assert_eq[String]("1", key.text)
    h.assert_eq[String]("b", (pairs(1)?._2 as YamlScalar).text)
    h.assert_eq[USize](1, (pairs(2)?._1 as YamlSequence).items.size())
    h.assert_eq[USize](1, (pairs(3)?._1 as YamlMapping).pairs.size())

class \nodoc\ iso _Failures is UnitTest
  fun name(): String => "yaml/errors"

  fun apply(h: TestHelper) ? =>
    let invalid = String.from_array([as U8: 255])
    let sources =
      [
      ""; "[,]"; "x: [1"; "*missing"; "%YAML 1.2\nx"; "!!int nope"
      "!bad!a value"; "x: y\n  z: w"; "\"\\uD800\""; invalid; "foo: |\n\t"
      ]
    for source in sources.values() do
      let e = Yaml.parse(source) as YamlError
      h.assert_true(e.line > 0)
      h.assert_true(e.column > 0)
    end
    let bad = Yaml.parse("---\r\n\"é\\xZZ\"") as YamlError
    h.assert_eq[USize](2, bad.line)
    h.assert_eq[USize](6, bad.column)
    let alias = YamlAlias("a")
    let nodes =
      [ as YamlNode:
      YamlScalar(invalid)
      YamlScalar("x", "tag:yaml.org,2002:int")
      YamlSequence([], "tag:yaml.org,2002:map")
      YamlMapping([], "tag:yaml.org,2002:seq")
      YamlSequence([alias; alias], "tag:yaml.org,2002:seq", "a")
      YamlScalar("x", "!", "bad anchor")
      ]
    for node in nodes.values() do
      let failure = Yaml.emit(YamlDocument(node)) as YamlError
      h.assert_eq[USize](0, failure.line)
    end

class \nodoc\ iso _Strings is UnitTest
  fun name(): String => "yaml/string-round-trip"

  fun apply(h: TestHelper) ? =>
    let doc = Yaml.parse("!items &a [0xFF, !!float 1]") as YamlDocument
    let copy' = Yaml.parse(Yaml.emit(doc) as String) as YamlDocument
    let items = copy'.root as YamlSequence
    h.assert_eq[String]("!items", items.yaml_tag)
    h.assert_eq[String]("a", items.anchor)
    h.assert_eq[String]("0xFF", (items.items(0)? as YamlScalar).text)
    let f = items.items(1)? as YamlScalar
    h.assert_eq[String]("tag:yaml.org,2002:float", f.yaml_tag)
    h.assert_eq[String]("1", f.text)
    for prefix in [""; "true"; "null"; "0"; "---"; "é"; "😃"].values() do
      let suffixes = [""; "\x00"; "\n"; "\r"; "\t"; "\\"; "\""; "} : "; "#"]
      for suffix in suffixes.values() do
        let s: String = prefix + suffix
        let source = Yaml.emit(YamlDocument(YamlScalar(s))) as String
        let copy = (Yaml.parse(source) as YamlDocument).root as YamlScalar
        h.assert_eq[String](s, copy.text)
        h.assert_eq[String]("tag:yaml.org,2002:str", copy.yaml_tag)
      end
    end

class \nodoc\ iso _Limits is UnitTest
  fun name(): String => "yaml/limits"

  fun apply(h: TestHelper) ? =>
    let deep: String = "[".repeat_str(101) + "0" + "]".repeat_str(101)
    h.assert_true((Yaml.parse(deep) as YamlError).message.contains("100"))
    let chain = recover iso String .> append("[&n0 [0]") end
    var i: USize = 0
    while i < 101 do
      chain.append(", &n" + (i + 1).string() + " [*n" + i.string() + "]")
      i = i + 1
    end
    chain.append(", {*n101 : x}]")
    let e = Yaml.parse(consume chain) as YamlError
    h.assert_true(e.message.contains("100"))

class \nodoc\ iso _Syntax is UnitTest
  fun name(): String => "yaml/syntax"

  fun apply(h: TestHelper) ? =>
    for bom in [""; "\uFEFF"].values() do
      let marker = Yaml.parse(bom + "--- true") as YamlDocument
      h.assert_true((marker.root as YamlScalar).bool()?)
      let src: String = bom + "%YAML 1.2\r\n---\r\nfoo: 'it''s: fine'\rbar: 2"
      let doc = Yaml.parse(src) as YamlDocument
      let value = doc.lookup(doc.root as YamlMapping, "foo")? as YamlScalar
      h.assert_eq[String]("it's: fine", value.text)
      let map = Yaml.parse(bom + "a: 1\nb: 2") as YamlDocument
      h.assert_eq[USize](2, (map.root as YamlMapping).pairs.size())
    end
    for source in ["!<> true"; "!<!> x"; "x: a\n\tb"].values() do
      h.assert_true((Yaml.parse(source) as YamlError).line > 0)
    end
    let stream = "--- a\n\uFEFF--- b\n"
    let docs = Yaml.parse_all(stream) as Array[YamlDocument] val
    h.assert_eq[USize](2, docs.size())
    h.assert_eq[String]("b", (docs(1)?.root as YamlScalar).text)
    h.assert_eq[USize](1, (Yaml.parse(stream) as YamlError).line)
    let invalid = ["a: [!!str\nx]"; "a: \"x\\\ny\""; "{\"a\":#x\n  1}"]
    for source in invalid.values() do
      h.assert_true((Yaml.parse(source) as YamlError).line > 0)
    end
    let k: String = "é".repeat_str(1024)
    let ok = Yaml.parse(k + ": 1") as YamlDocument
    h.assert_eq[USize](1, (ok.root as YamlMapping).pairs.size())
    for source in [as String: k + "x: 1"; "[" + k + "x: 1]"].values() do
      h.assert_true((Yaml.parse(source) as YamlError).message.contains("1024"))
    end
    let e = Yaml.parse("a: !!int nope\nb: 2\n") as YamlError
    h.assert_eq[USize](1, e.line)
    h.assert_eq[USize](4, e.column)

class \nodoc\ iso _Validation is UnitTest
  fun name(): String => "yaml/validation"

  fun apply(h: TestHelper) ? =>
    let anchor = YamlScalar("x", "tag:yaml.org,2002:str", "bad anchor")
    let invalid = Yaml.emit(YamlDocument(anchor)) as YamlError
    h.assert_eq[String]("Invalid anchor", invalid.message)
    h.assert_eq[USize](0, invalid.line)
    h.assert_eq[USize](0, invalid.column)
    h.assert_false(YamlScalar("x", "tag:yaml.org,2002:null").is_null())
    h.assert_error({()? => YamlScalar.plain("0x8000000000000000").i64()? })
    let deep: String = "[".repeat_str(100) + "0" + "]".repeat_str(100)
    let doc = Yaml.parse(deep) as YamlDocument
    h.assert_eq[String](deep + "\n", Yaml.emit(doc) as String)
    let block = YamlBlock.emit(doc) as String
    let copy = Yaml.parse(block) as YamlDocument
    h.assert_eq[String](deep + "\n", Yaml.emit(copy) as String)
    let cycle = Yaml.parse("&a {*a : x}") as YamlError
    h.assert_true(cycle.message.contains("100"))
    let k: String = "1".repeat_str(4096)
    let power = "1e17014118346046923173168730371588410572"
    for key in [as String: k; power + "7"].values() do
      let m = Yaml.parse("? " + key + "\n: v") as YamlDocument
      h.assert_eq[USize](1, (m.root as YamlMapping).pairs.size())
    end
    for key in [as String: k + "1"; power + "8"].values() do
      let e = Yaml.parse("? " + key + "\n: v") as YamlError
      h.assert_eq[USize](1, e.line)
    end
    let huge = Yaml.parse("{" + power + "8: 1}") as YamlError
    h.assert_true(huge.message.contains("128-bit"))
    // The root and 999 sequences of 1000 scalars take one million visits.
    let leaf = YamlScalar("x")
    let row = YamlSequence(recover val Array[YamlNode].init(leaf, 1000) end)
    let rows = recover iso Array[YamlNode].init(row, 999) end
    let full = YamlSequence(consume rows)
    h.assert_true(YamlDocument(full).resolve(full)? is full)
    let over = YamlDocument(YamlSequence([full]))
    h.assert_error({()? => over.resolve(full)? })

class \nodoc\ iso _BlockOutput is UnitTest
  fun name(): String => "yaml/block-output"

  fun apply(h: TestHelper) ? =>
    let source = "a: [1, {b: 'true'}, [], {}]\n? [c, d]\n: 'line'\n"
    let doc = Yaml.parse(source) as YamlDocument
    let expected: String =
      "\"a\":\n  - 1\n  -\n    \"b\": \"true\"\n  - []\n  - {}\n" +
      "? [\"c\", \"d\"]\n: \"line\"\n"
    h.assert_eq[String](expected, YamlBlock.emit(doc) as String)
    let flow: String =
      "{\"a\": [1, {\"b\": \"true\"}, [], {}], ? [\"c\", \"d\"] : \"line\"}\n"
    h.assert_eq[String](flow, Yaml.emit(doc) as String)
    let tags = Yaml.parse("[\"12\", 12, ! 12]") as YamlDocument
    let output = YamlBlock.emit(tags) as String
    h.assert_eq[String]("- \"12\"\n- 12\n- \"12\"\n", output)
    let xs = ((Yaml.parse(output) as YamlDocument).root as YamlSequence).items
    h.assert_eq[String](
      "tag:yaml.org,2002:str",
      (xs(0)? as YamlScalar).yaml_tag)
    h.assert_eq[I64](12, (xs(1)? as YamlScalar).i64()?)
    h.assert_eq[String](
      "tag:yaml.org,2002:str",
      (xs(2)? as YamlScalar).yaml_tag)

class \nodoc\ iso _BlockStream is UnitTest
  fun name(): String => "yaml/block-stream"

  fun apply(h: TestHelper) ? =>
    h.assert_eq[String]("", YamlBlock.emit_all([]) as String)
    let root = YamlSequence([YamlAlias("x")], "!loop", "x")
    let first = YamlDocument(YamlMapping([(YamlScalar("key"), root)]))
    let second = YamlDocument(YamlScalar("a\nb"))
    let output = YamlBlock.emit_all([first; second]) as String
    let expected = "---\n\"key\": &x !<!loop>\n  - *x\n---\n\"a\\nb\"\n"
    h.assert_eq[String](expected, output)
    let docs = Yaml.parse_all(output) as Array[YamlDocument] val
    h.assert_eq[USize](2, docs.size())
    let doc = docs(0)?
    let seq = doc.lookup(doc.root as YamlMapping, "key")? as YamlSequence
    h.assert_eq[String]("!loop", seq.yaml_tag)
    h.assert_true(doc.resolve(seq.items(0)?)? is seq)
    let bad = YamlDocument(YamlAlias("x"))
    let e = YamlBlock.emit_all([first; bad]) as YamlError
    h.assert_eq[String]("Undefined alias", e.message)
    h.assert_eq[String](e.message, (YamlBlock.emit(bad) as YamlError).message)

class \nodoc\ iso _EscapedKeys is UnitTest
  fun name(): String => "yaml/escaped-keys"

  fun apply(h: TestHelper) ? =>
    // Each NUL needs six characters in a quoted key. The quotes add two.
    for n in [as USize: 170; 171].values() do
      let key: String = "\x00".repeat_str(n)
      let doc = YamlDocument(YamlMapping([(YamlScalar(key), YamlScalar("v"))]))
      let flow = Yaml.emit(doc) as String
      let block = YamlBlock.emit(doc) as String
      h.assert_eq[Bool](n == 171, flow.at("{? "))
      h.assert_eq[Bool](n == 171, block.at("? "))
      for text in [flow; block].values() do
        let copy = Yaml.parse(text) as YamlDocument
        let value = copy.lookup(copy.root as YamlMapping, key)? as YamlScalar
        h.assert_eq[String]("v", value.text)
      end
    end

class \nodoc\ iso _Characters is UnitTest
  fun name(): String => "yaml/characters"

  fun apply(h: TestHelper) ? =>
    for s in ["\x7F"; "\u0086"; "\uFFFE"; "\uFFFF"; "\uFEFF"].values() do
      for q in ["'"; "\""].values() do
        let doc = Yaml.parse(q + s + q) as YamlDocument
        h.assert_eq[String](s, (doc.root as YamlScalar).text)
        let copy = Yaml.parse(Yaml.emit(doc) as String) as YamlDocument
        h.assert_eq[String](s, (copy.root as YamlScalar).text)
      end
      let outside =
        [as String: "a" + s; "|\n  x" + s; "'ok' # " + s; "# " + s + "\n'ok'"]
      for input in outside.values() do
        h.assert_true((Yaml.parse(input) as YamlError).line > 0)
      end
      let bad = YamlDocument(YamlScalar.plain("a", "b" + s))
      h.assert_true((Yaml.emit(bad) as YamlError).line == 0)
      h.assert_true((YamlBlock.emit(bad) as YamlError).line == 0)
    end
    let error_at = Yaml.parse("\uFEFFa\x01") as YamlError
    h.assert_eq[USize](2, error_at.column)
    let last = Yaml.parse("\"\\uDBFF\\uDFFF\"") as YamlDocument
    h.assert_eq[String]("\U10FFFF", (last.root as YamlScalar).text)
    let emoji = Yaml.parse("\"\\uD83D\\uDE00\"") as YamlDocument
    h.assert_eq[String]("😀", (emoji.root as YamlScalar).text)
    let invalid =
      [
        "\\uDC00"; "\\uD800\\u0000"; "\\uD800\\uD800"; "\\U0000D800\\uDC00"
        "\\uD800\\uE000"
        "\\U00110000"; "\x1F"; "\x00"
        String.from_array([0xC0; 0xAF])
        String.from_array([0xED; 0xA0; 0x80])
      ]
    for bad in invalid.values() do
      h.assert_true((Yaml.parse("\"" + bad + "\"") as YamlError).line > 0)
    end
    let empty = Yaml.parse(">-\n...\n") as YamlDocument
    let dots = Yaml.parse(">-\n  ...\n") as YamlDocument
    h.assert_eq[String]("", (empty.root as YamlScalar).text)
    h.assert_eq[String]("...", (dots.root as YamlScalar).text)

class \nodoc\ iso _ByteInput is UnitTest
  fun name(): String => "yaml/byte-input"

  fun apply(h: TestHelper) ? =>
    let be16 = String.from_array([0xFE; 0xFF])
    let le16 = String.from_array([0xFF; 0xFE])
    let be32 = String.from_array([0; 0; 0xFE; 0xFF])
    let le32 = String.from_array([0xFF; 0xFE; 0; 0])
    for mark in [be16; le16; be32; le32; "\uFEFF"].values() do
      let blank = Yaml.parse_all_bytes(mark.array()) as Array[YamlDocument] val
      h.assert_eq[USize](0, blank.size())
    end
    for short in ["a\x00"; "\x00a"].values() do
      let one = Yaml.parse_bytes(short.array()) as YamlDocument
      h.assert_eq[String]("a", (one.root as YamlScalar).text)
    end
    let marked =
      [ as String:
        be16 + String.from_array([0x03; 0xA9])
        le16 + String.from_array([0xA9; 0x03])
        be32 + String.from_array([0; 0; 0x03; 0xA9])
        le32 + String.from_array([0xA9; 0x03; 0; 0])
      ]
    for input in marked.values() do
      let first = Yaml.parse_bytes(input.array()) as YamlDocument
      h.assert_eq[String]("Ω", (first.root as YamlScalar).text)
    end
    let samples =
      [
        ("", "a😀")
        ("\uFEFF", "a😀")
        (be16, String.from_array([0; 0x61; 0xD8; 0x3D; 0xDE; 0]))
        (le16, String.from_array([0x61; 0; 0x3D; 0xD8; 0; 0xDE]))
        (be32, String.from_array([0; 0; 0; 0x61; 0; 0x01; 0xF6; 0]))
        (le32, String.from_array([0x61; 0; 0; 0; 0; 0xF6; 0x01; 0]))
      ]
    for (mark, body) in samples.values() do
      for s in [body; mark + body].values() do
        let doc = Yaml.parse_bytes(s.array()) as YamlDocument
        h.assert_eq[String]("a😀", (doc.root as YamlScalar).text)
      end
    end
    let stream = "1\x00\n\x00-\x00-\x00-\x00 \x002\x00"
    let docs = Yaml.parse_all_bytes(stream.array()) as Array[YamlDocument] val
    h.assert_eq[USize](2, docs.size())
    h.assert_eq[I64](2, (docs(1)?.root as YamlScalar).i64()?)
    h.assert_true((Yaml.parse_bytes(stream.array()) as YamlError).line > 0)
    h.assert_true((Yaml.parse(stream) as YamlError).line > 0)
    let empty = Yaml.parse_all_bytes("".array()) as Array[YamlDocument] val
    h.assert_eq[USize](0, empty.size())

class \nodoc\ iso _MalformedBytes is UnitTest
  fun name(): String => "yaml/malformed-bytes"

  fun apply(h: TestHelper) ? =>
    let invalid =
      [
        String.from_array([0xFF])
        String.from_array([0xFF; 0xFE; 0x61])
        String.from_array([0xFE; 0xFF; 0xD8; 0])
        String.from_array([0xFF; 0xFE; 0; 0xDC])
        String.from_array([0xFE; 0xFF; 0xD8; 0; 0; 0x61])
        String.from_array([0; 0; 0xFE; 0xFF; 0; 0; 0])
        String.from_array([0xFF; 0xFE; 0; 0; 0; 0; 0x11; 0])
        String.from_array([0; 0; 0xFE; 0xFF; 0; 0; 0xD8; 0])
      ]
    for s in invalid.values() do
      h.assert_true((Yaml.parse_all_bytes(s.array()) as YamlError).line > 0)
    end
    for (prefix, line) in [("", USize(1)); ("\r\x00\n\x00", USize(2))].values()
    do
      let mark = String.from_array([0xFF; 0xFE])
      let bytes: String = mark + prefix + String.from_array([0xE9; 0; 0; 0xD8])
      let e = Yaml.parse_bytes(bytes.array()) as YamlError
      h.assert_eq[USize](line, e.line)
      h.assert_eq[USize](3, e.column)
    end

class \nodoc\ iso _Marks is UnitTest
  fun name(): String => "yaml/document-marks"

  fun apply(h: TestHelper) ? =>
    for root in ["a"; "[a]"; "a: b"].values() do
      let stream: String = root + "\n\uFEFF# next\n\n--- b"
      let docs = Yaml.parse_all(stream) as Array[YamlDocument] val
      h.assert_eq[USize](2, docs.size())
      h.assert_eq[String]("b", (docs(1)?.root as YamlScalar).text)
    end
    for bad in ["a\x7F\n\uFEFF--- b"; " \uFEFFa"; "a\n\uFEFFb"].values() do
      h.assert_true((Yaml.parse_all(bad) as YamlError).line > 0)
    end
    let syntax = Yaml.parse("\"a\n\uFEFF\\xZZ\"") as YamlError
    h.assert_eq[USize](2, syntax.line)
    h.assert_eq[USize](6, syntax.column)
    let control = Yaml.parse("\"a\n\uFEFF\x01\"") as YamlError
    h.assert_eq[USize](4, control.column)
    let bytes: Array[U8] val = [34; 0; 97; 0; 10; 0; 255; 254; 0; 216]
    let broken = Yaml.parse_bytes(bytes) as YamlError
    h.assert_eq[USize](2, broken.line)
    h.assert_eq[USize](4, broken.column)
    let repeated = Yaml.parse("\uFEFF\uFEFFa\x01") as YamlError
    h.assert_eq[USize](2, repeated.column)
    for suffix in ["# next\n"; "...\n"].values() do
      let one = Yaml.parse_all("a\n\uFEFF" + suffix) as Array[YamlDocument] val
      h.assert_eq[USize](1, one.size())
    end
    let later = Yaml.parse_all("a\n\uFEFF--- \x01") as YamlError
    h.assert_eq[USize](5, later.column)
