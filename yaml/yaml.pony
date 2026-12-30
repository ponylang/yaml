"""
Read a UTF-8 YAML stream with Yaml.parse_all or a single document with
Yaml.parse. Match the result on YamlError before using it. Build immutable
nodes directly to write a document. Yaml.emit and Yaml.emit_all validate the
graph and write flow collections. Tags, anchors and scalar text survive a
round trip. Comments and presentation styles do not.
"""
use c = "collections"

primitive Yaml
  """
  Read and write YAML 1.2 Core documents in memory.
  """
  fun parse(source: String): (YamlDocument | YamlError) =>
    """
    Require exactly one document. An explicit empty document is null.
    """
    match \exhaustive\ parse_all(source)
    | let e: YamlError => e
    | let docs: Array[YamlDocument] val =>
      try
        if docs.size() == 1 then return docs(0)? end
      end
      YamlError("Expected one document", 1, 1)
    end

  fun parse_all(source: String): (Array[YamlDocument] val | YamlError) =>
    """
    Read the whole stream. Return no partial results on failure.
    """
    _Reader(source).parse()

  fun emit(doc: YamlDocument): (String | YamlError) =>
    """
    Write a single document with a trailing line break.
    """
    recover val _Writer.emit([doc], false) end

  fun emit_all(docs: Array[YamlDocument] val): (String | YamlError) =>
    """
    Write an explicit start marker for each document.
    """
    recover val _Writer.emit(docs, true) end

class val YamlError is Stringable
  """
  Input lines and byte columns start at one. Output errors have zero for
  both fields. Messages omit source text.
  """
  let message: String
  let line: USize
  let column: USize

  new val create(message': String, line': USize = 0, column': USize = 0) =>
    """
    Record the reason and optional input position.
    """
    message = message'
    line = line'
    column = column'

  fun string(): String iso^ =>
    """
    Include the position when available.
    """
    if line == 0 then return message.clone() end
    line.string() + ":" + column.string() + ": " + message

type YamlNode is (YamlScalar | YamlSequence | YamlMapping | YamlAlias)
  """
  A node occurrence. An alias refers to an earlier anchor.
  """

class val YamlDocument
  """
  A root node and the anchor bindings for this document.
  """
  let root: YamlNode
  let _targets: c.MapIs[YamlAlias, YamlNode] val
  let _bad_node: YamlNode
  let _failure: (YamlError | None)

  new val create(root': YamlNode) =>
    """
    Build a document. Yaml.emit reports any validation failure.
    """
    root = root'
    (_targets, _failure, _bad_node) = recover val _Graph.check(root') end

  fun _problem(): YamlNode => _bad_node
  fun _error(): (YamlError | None) => _failure

  fun resolve(node: YamlNode): YamlNode ? =>
    """
    Follow one alias. Fail for an unbound alias or invalid document.
    """
    if _failure isnt None then error end
    match node
    | let a: YamlAlias => _targets(a)?
    else
      node
    end

  fun lookup(mapping: YamlMapping, key: String): YamlNode ? =>
    """
    Resolve a string key and its value. Fail if the key is absent.
    """
    for (k, v) in mapping.pairs.values() do
      match resolve(k)?
      | let s: YamlScalar =>
        if (s.yaml_tag == _Core.str()) and (s.text == key) then
          return resolve(v)?
        end
      end
    end
    error

class val YamlSequence
  """
  An ordered collection of nodes.
  """
  let items: Array[YamlNode] val
  let yaml_tag: String
  let anchor: String

  new val create(
    items': Array[YamlNode] val,
    yaml_tag': String = "tag:yaml.org,2002:seq",
    anchor': String = "")
  =>
    """
    Use an empty anchor for an unnamed sequence.
    """
    items = items'
    yaml_tag = yaml_tag'
    anchor = anchor'

class val YamlMapping
  """
  Keys and values in input order. A valid document has unique keys.
  """
  let pairs: Array[(YamlNode, YamlNode)] val
  let yaml_tag: String
  let anchor: String

  new val create(
    pairs': Array[(YamlNode, YamlNode)] val,
    yaml_tag': String = "tag:yaml.org,2002:map",
    anchor': String = "")
  =>
    """
    Use an empty anchor for an unnamed mapping.
    """
    pairs = pairs'
    yaml_tag = yaml_tag'
    anchor = anchor'

class val YamlAlias
  """
  A reference to the most recent preceding anchor with this name.
  """
  let name: String

  new val create(name': String) =>
    """
    Create a separate alias for each reference.
    """
    name = name'

class val YamlScalar
  """
  Scalar text and its expanded tag. Text retains the numeric spelling.
  """
  let text: String
  let yaml_tag: String
  let anchor: String

  new val create(
    text': String,
    yaml_tag': String = "tag:yaml.org,2002:str",
    anchor': String = "")
  =>
    """
    Construct a string unless the caller supplies an explicit tag.
    """
    text = text'
    yaml_tag = yaml_tag'
    anchor = anchor'

  new val plain(text': String, anchor': String = "") =>
    """
    Resolve plain text with the Core schema.
    """
    text = text'
    yaml_tag = _Core.resolve(text')
    anchor = anchor'

  fun is_null(): Bool =>
    """
    Return true for a null scalar.
    """
    (yaml_tag == _Core.null_tag()) and (_Core.resolve(text) == yaml_tag)

  fun bool(): Bool ? =>
    """
    Read a Boolean. Fail for other types or invalid text.
    """
    if (yaml_tag != _Core.boolean()) or (_Core.resolve(text) != yaml_tag) then
      error
    end
    text.lower() == "true"

  fun i64(): I64 ? =>
    """
    Read a signed integer. Fail on a type mismatch or overflow.
    """
    if (yaml_tag != _Core.int()) or (_Core.resolve(text) != yaml_tag) then
      error
    end
    if text.at("0x") or text.at("0o") then
      let base: I64 = if text.at("0x") then 16 else 8 end
      var result: I64 = 0
      for b in text.trim(2).values() do
        result = (result *? base) +? _Core.digit(b).i64()
      end
      result
    else
      _Core.integer(text)?.i64()?
    end

  fun f64(): F64 ? =>
    """
    Read a float. Fail for a different type or invalid spelling.
    """
    if (yaml_tag != _Core.float()) or not _Core.is_float(text) then error end
    match text.lower()
    | ".inf" | "+.inf" => F64(1) / 0
    | "-.inf" => F64(-1) / 0
    | ".nan" => F64(0) / 0
    else
      text.f64()?
    end
