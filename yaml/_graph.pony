use c = "collections"

primitive _QuotedSource
primitive _UnquotedSource

primitive _Text
  fun invalid(s: String, mode: (_QuotedSource | _UnquotedSource | None) = None)
    : (USize | None)
  =>
    var i: USize = 0
    while i < s.size() do
      try
        (let u, let width) = s.utf32(i.isize())?
        if ((u == 0xFFFD) and (width == 1)) or not _Encoding.scalar(u)
        then
          return i
        end
        if (mode isnt None) and ((u < 32) or (mode is _UnquotedSource)) and
          ((u == 0xFEFF) or not printable(u))
        then
          return i
        end
        i = i + width.usize()
      else
        return i
      end
    end
    None

  fun printable(u: U32): Bool =>
    (u == 9) or (u == 10) or (u == 13) or (u == 0x85) or
      ((u >= 32) and (u <= 126)) or
      ((u >= 160) and (u != 0xFFFE) and (u != 0xFFFF))

  fun flow(b: U8): Bool =>
    (b == '[') or (b == ']') or (b == '{') or (b == '}') or (b == ',')

  fun name(s: String): Bool =>
    if s.size() == 0 then return false end
    if invalid(s, _UnquotedSource) isnt None then return false end
    for b in s.values() do
      if (b <= 32) or flow(b) then return false end
    end
    true

class _Graph
  let _anchors: c.Map[String, YamlNode] = _anchors.create()
  let _targets: c.MapIs[YamlAlias, YamlNode] = _targets.create()
  let _ids: c.Map[String, USize] = _ids.create()
  var _problem: YamlNode = YamlScalar("")
  var _reason: String = "Invalid key"
  var _remaining: USize = 1_000_000

  fun ref check(root: YamlNode)
    : (c.MapIs[YamlAlias, YamlNode], (YamlError | None), YamlNode)
  =>
    try
      _visit(root, 0)?
      (_targets, None, root)
    else
      (_targets, YamlError(_reason), _problem)
    end

  fun ref _fail(reason: String) ? =>
    _reason = reason
    error

  fun ref _step(depth: USize) ? =>
    if depth > 100 then _fail("Nesting exceeds 100 levels")? end
    if _remaining == 0 then _fail("Document work limit exceeded")? end
    _remaining = _remaining - 1

  fun ref _visit(node: YamlNode, depth: USize) ? =>
    _problem = node
    _step(depth)?
    match node
    | let a: YamlAlias =>
      if _targets.contains(a) then _fail("Repeated alias object")? end
      if not _anchors.contains(a.name) then _fail("Undefined alias")? end
      _targets(a) = _anchors(a.name)?
      return
    end
    let value = node as (YamlScalar | YamlSequence | YamlMapping)
    (let t, let anchor) = _Properties(value)
    if (t.size() == 0) or (t == "!") or (_Text.invalid(t) isnt None) then
      _fail("Invalid tag")?
    end
    if anchor != "" then
      if not _Text.name(anchor) then _fail("Invalid anchor")? end
      _anchors(anchor) = value
    end
    match value
    | let _: YamlSequence if t == _Core.map() => _fail("Wrong sequence tag")?
    | let _: YamlMapping if t == _Core.seq() => _fail("Wrong mapping tag")?
    | let _: YamlScalar if (t == _Core.map()) or (t == _Core.seq()) =>
      _fail("Wrong scalar tag")?
    end
    if (t == _Core.int()) or (t == _Core.null_tag()) or
      (t == _Core.boolean()) or (t == _Core.float()) or (t == _Core.str())
    then
      let s =
        match value
        | let scalar: YamlScalar => scalar.text
        else
          _fail("Scalar tag on collection")?
          error
        end
      if (t != _Core.str()) and (_Core.resolve(s) != t) and
        not ((t == _Core.float()) and _Core.is_float(s))
      then
        _fail("Invalid scalar value for tag")?
      end
    end
    match \exhaustive\ value
    | let s: YamlScalar =>
      if _Text.invalid(s.text) isnt None then _fail("Invalid UTF-8")? end
    | let seq: YamlSequence =>
      for item in seq.items.values() do _visit(item, depth + 1)? end
    | let m: YamlMapping =>
      let seen = c.Set[USize]
      for (k, v) in m.pairs.values() do
        _visit(k, depth + 1)?
        _problem = k
        let id = _key(k, 0)?
        if seen.contains(id) then _fail("Duplicate key")? end
        seen.set(id)
        _visit(v, depth + 1)?
      end
    end

  // Key equality ignores mapping order and anchor names. Traversal through
  // aliases counts toward the same work limit as the rest of the document.
  fun ref _key(node: YamlNode, depth: USize): USize ? =>
    _step(depth)?
    match node
    | let a: YamlAlias => return _key(_targets(a)?, depth + 1)?
    end
    let value = node as (YamlScalar | YamlSequence | YamlMapping)
    (let t, _) = _Properties(value)
    let buf = recover iso String end
    buf.append(t.size().string())
    buf.push(':')
    buf.append(t)
    match \exhaustive\ value
    | let s: YamlScalar =>
      buf.push('=')
      if (t == _Core.int()) and (s.text.size() > 4096) then
        _fail("Integer key too long")?
      end
      try
        buf.append(_Core.canonical(s)?)
      else
        _fail("Float key exponent exceeds signed 128-bit range")?
      end
    | let seq: YamlSequence =>
      buf.push('[')
      for item in seq.items.values() do
        buf.append(_key(item, depth + 1)?.string())
        buf.push(',')
      end
    | let m: YamlMapping =>
      buf.push('{')
      let pairs = Array[String]
      for (k, v) in m.pairs.values() do
        let key = _key(k, depth + 1)?.string()
        pairs.push(key + ":" + _key(v, depth + 1)?.string())
      end
      c.Sort[Array[String], String](pairs)
      for pair in pairs.values() do
        buf.append(pair)
        buf.push(',')
      end
    end
    let key: String = consume buf
    _ids.insert_if_absent(key, _ids.size())

primitive _Properties
  fun apply(value: (YamlScalar | YamlSequence | YamlMapping))
    : (String, String)
  =>
    match \exhaustive\ value
    | let s: YamlScalar => (s.yaml_tag, s.anchor)
    | let s: YamlSequence => (s.yaml_tag, s.anchor)
    | let m: YamlMapping => (m.yaml_tag, m.anchor)
    end
