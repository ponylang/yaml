use "../../yaml"

class \nodoc\ _Events
  let _lines: Array[String] val
  var index: USize = 0

  new create(lines: Array[String] val) => _lines = lines

  fun ref _next(): String ? =>
    index = index + 1
    _lines(index - 1)?

  fun ref stream(docs: Array[YamlDocument] val) ? =>
    if _next()? != "+STR" then error end
    for doc in docs.values() do
      let start = _next()?
      if (start != "+DOC") and (start != "+DOC ---") then error end
      _node(doc.root)?
      let finish = _next()?
      if (finish != "-DOC") and (finish != "-DOC ...") then error end
    end
    if _next()? != "-STR" then error end
    if (index < _lines.size()) and (_next()? != "") then error end
    if index != _lines.size() then error end

  fun ref _node(node: YamlNode) ? =>
    let line = _next()?
    match \exhaustive\ node
    | let a: YamlAlias =>
      if line != ("=ALI *" + a.name) then error end
    | let s: YamlScalar =>
      if not line.at("=VAL ") then error end
      (let t, let content) = _properties(line.trim(5), s.anchor)?
      let expected =
        if t == "!" then "tag:yaml.org,2002:str"
        elseif t != "" then t
        elseif content.at(":") then YamlScalar.plain(s.text).yaml_tag
        else "tag:yaml.org,2002:str"
        end
      if (s.yaml_tag != expected) or (content.size() == 0) or
        (content.trim(1) != _escape(s.text))
      then
        error
      end
    | let seq: YamlSequence =>
      _collection(line, "+SEQ", "[]", seq.anchor, seq.yaml_tag)?
      for item in seq.items.values() do _node(item)? end
      if _next()? != "-SEQ" then error end
    | let m: YamlMapping =>
      _collection(line, "+MAP", "{}", m.anchor, m.yaml_tag)?
      for (k, v) in m.pairs.values() do
        _node(k)?
        _node(v)?
      end
      if _next()? != "-MAP" then error end
    end

  fun _collection(
    line: String,
    kind: String,
    flow: String,
    anchor: String,
    t: String)
    ?
  =>
    let default =
      if kind == "+MAP" then "tag:yaml.org,2002:map"
      else "tag:yaml.org,2002:seq"
      end
    if line == kind then
      if (anchor != "") or (t != default) then error end
      return
    end
    if not line.at(kind + " ") then error end
    var rest = line.trim(5)
    if rest.at(flow) then rest = rest.trim(3) end
    (let expected, let extra) = _properties(rest, anchor)?
    if extra != "" then error end
    if (expected == "") or (expected == "!") then
      if t != default then error end
    elseif t != expected then
      error
    end

  fun _properties(line: String, anchor: String): (String, String) ? =>
    var rest = line
    if rest.at("&") then
      let stop = try rest.find(" ")?.usize() else rest.size() end
      if rest.trim(1, stop) != anchor then error end
      rest = rest.trim(stop + 1)
    elseif anchor != "" then
      error
    end
    if rest.at("<") then
      let stop = rest.find(">")?.usize()
      (rest.trim(1, stop), rest.trim(stop + 2))
    else
      ("", rest)
    end

  fun _escape(s: String): String =>
    let text = s.clone()
    text.replace("\\", "\\\\")
    text.replace("\n", "\\n")
    text.replace("\r", "\\r")
    text.replace("\t", "\\t")
    text.replace("\b", "\\b")
    consume text
