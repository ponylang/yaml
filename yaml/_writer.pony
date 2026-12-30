class _Writer
  let _out: String ref = String

  fun ref emit(docs: Array[YamlDocument] val, markers: Bool)
    : (String ref | YamlError)
  =>
    for doc in docs.values() do
      match doc._error()
      | let e: YamlError => return e
      end
      if markers then _out.append("--- ") end
      try _node(doc.root)? else return YamlError("Invalid node") end
      _out.push('\n')
    end
    _out

  fun ref _node(node: YamlNode) ? =>
    match node
    | let a: YamlAlias =>
      _out.push('*')
      _out.append(a.name)
      return
    end
    let value = node as (YamlScalar | YamlSequence | YamlMapping)
    (_, let anchor) = _Properties(value)
    if anchor != "" then
      _out.push('&')
      _out.append(anchor)
      _out.push(' ')
    end
    match \exhaustive\ value
    | let s: YamlScalar =>
      if (s.yaml_tag != _Core.str()) and (s.text != "") and
        (s.yaml_tag == _Core.resolve(s.text))
      then
        _out.append(s.text)
      else
        _tag(s.yaml_tag, _Core.str())?
        _quote(s.text)?
      end
    | let seq: YamlSequence =>
      _tag(seq.yaml_tag, _Core.seq())?
      _out.push('[')
      for (i, item) in seq.items.pairs() do
        if i > 0 then _out.append(", ") end
        _node(item)?
      end
      _out.push(']')
    | let m: YamlMapping =>
      _tag(m.yaml_tag, _Core.map())?
      _out.push('{')
      for (i, pair) in m.pairs.pairs() do
        if i > 0 then _out.append(", ") end
        // Even if every byte needs a six-character escape, a short
        // string fits the 1024-character implicit key limit.
        let simple =
          match pair._1
          | let key: YamlScalar =>
            (key.yaml_tag == _Core.str()) and (key.anchor == "") and
              (key.text.size() <= 170)
          else false
          end
        if not simple then _out.append("? ") end
        _node(pair._1)?
        _out.append(if simple then ": " else " : " end)
        _node(pair._2)?
      end
      _out.push('}')
    end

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
    _out.append("> ")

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
