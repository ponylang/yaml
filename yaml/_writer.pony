class _Writer
  let _out: String ref = String
  let _spaces: String ref = String

  fun ref emit(
    docs: Array[YamlDocument] val,
    markers: Bool,
    block: Bool = false)
    : (String ref | YamlError)
  =>
    for doc in docs.values() do
      match doc._error()
      | let e: YamlError => return e
      end
      if markers then _out.append(if block then "---\n" else "--- " end) end
      try
        if block then _block(doc.root, 0)? else _node(doc.root)? end
      else
        return YamlError("Invalid node")
      end
      _out.push('\n')
    end
    _out

  // Even if every byte needs a six-character escape, a short string
  // fits the 1024-character implicit key limit.
  fun _simple(node: YamlNode): Bool =>
    match node
    | let key: YamlScalar =>
      (key.yaml_tag == _Core.str()) and (key.anchor == "") and
        (key.text.size() <= 170)
    else false
    end

  fun ref _line(indent: USize) =>
    _out.push('\n')
    while _spaces.size() < indent do _spaces.push(' ') end
    _out.append(_spaces, 0, indent)

  fun ref _header(anchor: String, t: String, default: String) ? =>
    if anchor != "" then
      _out.push('&')
      _out.append(anchor)
      if t != default then _out.push(' ') end
    end
    _tag(t, default)?

  fun ref _inline_header(anchor: String, t: String, default: String) ? =>
    _header(anchor, t, default)?
    if (anchor != "") or (t != default) then _out.push(' ') end

  fun ref _begin(anchor: String, t: String, default: String, indent: USize) ? =>
    let properties = (anchor != "") or (t != default)
    if properties then
      if indent > 0 then _out.push(' ') end
      _header(anchor, t, default)?
    end
    if properties or (indent > 0) then _line(indent) end

  fun ref _block(node: YamlNode, indent: USize) ? =>
    match node
    | let seq: YamlSequence if seq.items.size() > 0 =>
      _begin(seq.anchor, seq.yaml_tag, _Core.seq(), indent)?
      for (i, item) in seq.items.pairs() do
        if i > 0 then _line(indent) end
        _out.push('-')
        _block(item, indent + 2)?
      end
    | let m: YamlMapping if m.pairs.size() > 0 =>
      _begin(m.anchor, m.yaml_tag, _Core.map(), indent)?
      for (i, pair) in m.pairs.pairs() do
        if i > 0 then _line(indent) end
        let simple = _simple(pair._1)
        if not simple then _out.append("? ") end
        _node(pair._1)?
        if not simple then _line(indent) end
        _out.push(':')
        _block(pair._2, indent + 2)?
      end
    else
      if indent > 0 then _out.push(' ') end
      _node(node)?
    end

  fun ref _node(node: YamlNode) ? =>
    match node
    | let a: YamlAlias =>
      _out.push('*')
      _out.append(a.name)
      return
    end
    let value = node as (YamlScalar | YamlSequence | YamlMapping)
    match \exhaustive\ value
    | let s: YamlScalar =>
      let plain = _plain(s)
      let default = if plain then s.yaml_tag else _Core.str() end
      _inline_header(s.anchor, s.yaml_tag, default)?
      if plain then _out.append(s.text) else _quote(s.text)? end
    | let seq: YamlSequence =>
      _inline_header(seq.anchor, seq.yaml_tag, _Core.seq())?
      _out.push('[')
      for (i, item) in seq.items.pairs() do
        if i > 0 then _out.append(", ") end
        _node(item)?
      end
      _out.push(']')
    | let m: YamlMapping =>
      _inline_header(m.anchor, m.yaml_tag, _Core.map())?
      _out.push('{')
      for (i, pair) in m.pairs.pairs() do
        if i > 0 then _out.append(", ") end
        let simple = _simple(pair._1)
        if not simple then _out.append("? ") end
        _node(pair._1)?
        _out.append(if simple then ": " else " : " end)
        _node(pair._2)?
      end
      _out.push('}')
    end

  fun _plain(s: YamlScalar): Bool =>
    (s.yaml_tag != _Core.str()) and (s.text != "") and
      (s.yaml_tag == _Core.resolve(s.text))

  fun ref _tag(t: String, default: String) ? =>
    if t == default then return end
    _out.append("!<")
    for b in t.values() do
      if ((b >= 'a') and (b <= 'z')) or ((b >= 'A') and (b <= 'Z')) or
        (_Core.digit(b) < 10) or "-._~:/!,#".contains(String.from_array([b]))
      then
        _out.push(b)
      else
        _out.push('%')
        _hex(b.u32(), 2)?
      end
    end
    _out.push('>')

  fun ref _hex(n: U32, width: U32) ? =>
    var shift = width * 4
    while shift > 0 do
      shift = shift - 4
      _out.push("0123456789ABCDEF"(((n >> shift) and 15).usize())?)
    end

  fun ref _quote(s: String) ? =>
    _out.push('"')
    for u in s.runes() do
      match u
      | '"' => _out.append("\\\"")
      | '\\' => _out.append("\\\\")
      | '\n' => _out.append("\\n")
      | '\r' => _out.append("\\r")
      | '\t' => _out.append("\\t")
      else
        if (u < 32) or ((u >= 127) and (u <= 159)) or (u == 0xFEFF) or
          (u == 0x2028) or (u == 0x2029) or not _Text.printable(u)
        then
          _out.append("\\u")
          _hex(u, 4)?
        else
          _out.push_utf32(u)
        end
      end
    end
    _out.push('"')
