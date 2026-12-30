use c = "collections"

class _Reader
  let _s: String
  var _p: USize = 0
  var _checked: USize = 0
  var _origin: USize = 0
  var _reason: String = "Invalid YAML"
  let _positions: c.MapIs[YamlNode, USize] = _positions.create()
  let _handles: c.Map[String, String] = _handles.create()

  new create(source: String) =>
    _s = _normalize(source)

  fun tag _normalize(source: String): String =>
    if not source.contains("\r") then return source end
    let out = recover iso String(source.size()) end
    var start: USize = 0
    for (i, b) in source.array().pairs() do
      if b == '\r' then
        out.append(source, start, i - start)
        out.push('\n')
        start = i + 1
        if source.at("\n", start.isize()) then start = start + 1 end
      end
    end
    out.append(source, start)
    consume out

  fun _at(i: USize): U8 => try _s(i)? else 0 end
  fun _b(n: USize = 0): U8 => _at(_p + n)
  fun _space(b: U8): Bool => (b == ' ') or (b == '\t')
  fun _sep(b: U8): Bool => _space(b) or (b == '\n') or (b == 0)
  fun _start(): Bool => (_p == _origin) or (_at(_p - 1) == '\n')

  fun _col(): USize =>
    var i = _p
    while (i > _origin) and (_at(i - 1) != '\n') do i = i - 1 end
    _p - i

  fun ref _bad(reason: String) ? =>
    _reason = reason
    error

  fun _location(): YamlError =>
    var line: USize = 1
    for b in _s.trim(0, _p).values() do
      if b == '\n' then line = line + 1 end
    end
    YamlError(_reason, line, _col() + 1)

  fun ref input_error(reason: String): YamlError =>
    // Only the parser can distinguish a later document mark from quoted
    // U+FEFF. Inspect the valid prefix only for this ambiguous case.
    _p = _s.size()
    let start = _p - _col()
    if _s.at("\uFEFF", start.isize()) then
      _p = 0
      try _stream()? end
      _p = _s.size()
    end
    _reason = reason
    _location()

  fun ref parse(): (Array[YamlDocument] val | YamlError) =>
    match _Text.invalid(_s, _QuotedSource)
    | let i: USize =>
      return _Reader(_s.trim(0, i)).input_error("Invalid input character")
    end

    try
      let docs = _stream()?
      _outside()?
      docs
    else
      _location()
    end

  // Quoted scalars admit the wider JSON character set. Check the gaps
  // between them and document prefixes against YAML's printable set.
  fun ref _outside() ? =>
    match _Text.invalid(_s.trim(_checked, _p), _UnquotedSource)
    | let i: USize =>
      _p = _checked + i
      _bad("Invalid input character")?
    end

  fun ref _take(): U8 =>
    let b = _b()
    if b != 0 then _p = _p + 1 end
    b

  fun ref _spaces() =>
    while _space(_b()) do _p = _p + 1 end

  fun ref _line() =>
    while (_b() != 0) and (_b() != '\n') do _p = _p + 1 end

  fun ref _skip() =>
    repeat
      _spaces()
      if _b() == '#' then _line() end
      if _b() != '\n' then return end
      _p = _p + 1
    until false end

  fun ref _finish() ? =>
    if not _sep(_b()) then _bad("Expected end of line")? end
    _spaces()
    if (_b() != '#') and (_b() != '\n') and (_b() != 0) then
      _bad("Unexpected content")?
    end
    _skip()

  fun _marker(b: U8): Bool =>
    _start() and (_b() == b) and (_b(1) == b) and (_b(2) == b) and
      _sep(_b(3))

  fun _end(): Bool =>
    (_b() == 0) or _marker('-') or _marker('.') or
      (_start() and _s.at("\uFEFF", _p.isize()))

  fun _indicator(b: U8): Bool => (_b() == b) and _sep(_b(1))

  fun ref _word(): String =>
    let start = _p
    while not _sep(_b()) do _p = _p + 1 end
    _s.trim(start, _p)

  fun ref _directives() ? =>
    _handles.clear()
    var version = false
    var any = false
    while _start() and (_b() == '%') do
      any = true
      let name = _word()
      _spaces()
      match name
      | "%YAML" =>
        if version then _bad("Duplicate YAML directive")? end
        version = true
        let v = _word()
        if not v.at("1.") or (v.size() < 3) then
          _bad("Unsupported YAML version")?
        end
        for b in v.trim(2).values() do
          if _Core.digit(b) > 9 then _bad("Invalid version")? end
        end
      | "%TAG" =>
        let h = _word()
        if not h.at("!") or not h.at("!", -1) or _handles.contains(h) then
          _bad("Invalid tag handle")?
        end
        _spaces()
        let prefix = _word()
        if prefix == "" then _bad("Missing tag prefix")? end
        _handles(h) = _uri(prefix)?
      | "%" => _bad("Empty directive")?
      else _line()
      end
      _finish()?
    end
    if any and not _marker('-') then _bad("Missing document marker")? end
    if not _handles.contains("!") then _handles("!") = "!" end
    if not _handles.contains("!!") then
      _handles("!!") = "tag:yaml.org,2002:"
    end

  fun ref _stream(): Array[YamlDocument] val ? =>
    let docs = recover iso Array[YamlDocument] end
    var needs_marker = false
    _skip()
    while _b() != 0 do
      while _start() and _s.at("\uFEFF", _p.isize()) do
        _outside()?
        _p = _p + 3
        _origin = _p
        _checked = _p
        _skip()
      end
      if _b() == 0 then break end
      if _marker('.') then
        needs_marker = false
        _p = _p + 3
        _finish()?
        continue
      end
      if needs_marker and not _marker('-') then
        _bad("Missing document marker")?
      end
      _directives()?
      let explicit = _marker('-')
      if explicit then _p = _p + 3 end
      _positions.clear()
      let root = _block(-1, 0, explicit)?
      let doc = YamlDocument(root)
      match doc._error()
      | let e: YamlError =>
        try _p = _positions(doc._problem())? end
        _bad(e.message)?
      end
      docs.push(doc)
      needs_marker = true
      if not _end() then _bad("Unexpected content after document")? end
    end
    consume docs

  fun ref _uri(s: String): String ? =>
    if not s.contains("%") then return s end
    let buf = recover iso String end
    var i: USize = 0
    while i < s.size() do
      if s(i)? == '%' then
        let hi = _Core.digit(s(i + 1)?)
        let lo = _Core.digit(s(i + 2)?)
        if (hi > 15) or (lo > 15) then _bad("Invalid tag escape")? end
        buf.push((hi * 16) + lo)
        i = i + 3
      else
        buf.push(s(i)?)
        i = i + 1
      end
    end
    consume buf

  fun ref _name(): String ? =>
    let start = _p
    while not (_sep(_b()) or _Text.flow(_b())) do _p = _p + 1 end
    if start == _p then _bad("Expected a name")? end
    _s.trim(start, _p)

  fun ref _tag(): String ? =>
    if _b(1) == '<' then
      _p = _p + 2
      let start = _p
      while not _sep(_b()) and (_b() != '>') do _p = _p + 1 end
      if _take() != '>' then _bad("Unclosed tag")? end
      let t = _uri(_s.trim(start, _p - 1))?
      if (t == "") or (t == "!") then _bad("Invalid verbatim tag")? end
      return t
    end
    let name = _name()?
    if name == "!" then return name end
    let cut = try name.find("!", 1)?.usize() + 1 else USize(1) end
    let handle = name.trim(0, cut)
    if not _handles.contains(handle) or (cut == name.size()) then
      _bad("Invalid tag handle")?
    end
    _handles(handle)? + _uri(name.trim(cut))?

  fun ref _props(props: _Props, flow: Bool, parent: ISize) ? =>
    while (_b() == '!') or (_b() == '&') do
      if _b() == '!' then
        if props.t != "" then _bad("Duplicate tag")? end
        props.t = _tag()?
      else
        if props.a != "" then _bad("Duplicate anchor")? end
        _take()
        props.a = _name()?
      end
      if not _sep(_b()) and not (flow and _delimiter()) then
        _bad("Missing space after property")?
      end
      if flow then _gap(parent)? else _spaces() end
    end

  fun _mapping(): Bool =>
    if _indicator('?') or _indicator(':') then return true end
    var i = _p
    var level: USize = 0
    var quote: U8 = 0
    var first = true
    while (_at(i) != 0) and (_at(i) != '\n') do
      let b = _at(i)
      if quote != 0 then
        if (quote == '"') and (b == '\\') then i = i + 1
        elseif (quote == '\'') and (b == quote) and (_at(i + 1) == quote) then
          i = i + 1
        elseif b == quote then quote = 0
        end
      elseif first and ((b == '"') or (b == '\'')) then
        quote = b
        first = false
      elseif first and (b == '!') and (_at(i + 1) == '<') then
        while not _sep(_at(i + 1)) and (_at(i) != '>') do i = i + 1 end
      elseif first and ((b == '&') or (b == '!') or (b == '*')) then
        while not (_sep(_at(i + 1)) or _Text.flow(_at(i + 1))) do
          i = i + 1
        end
      elseif (first or (level > 0)) and ((b == '[') or (b == '{')) then
        level = level + 1
      elseif (level > 0) and ((b == ']') or (b == '}')) then
        level = level - 1
        first = false
      elseif (b == '#') and _space(_at(i - 1)) then return false
      elseif (level == 0) and (b == ':') and _sep(_at(i + 1)) then
        return true
      elseif not _space(b) then
        first =
          (level > 0) and
            ((b == ',') or (b == ':') or ((b == '?') and _sep(_at(i + 1))))
      end
      i = i + 1
    end
    false

  fun ref _block(
    parent: ISize,
    depth: USize,
    inline': Bool,
    indentless: Bool = false,
    compact: Bool = true)
    : YamlNode ?
  =>
    if depth > 100 then _bad("Nesting exceeds 100 levels")? end
    let props: _Props = _Props
    let separator = _p
    var pos = _p
    var marked = false
    var inline = inline'
    repeat
      _spaces()
      if (_b() == '#') or (_b() == '\n') then
        _skip()
        inline = false
      end
      if not marked then pos = _p end
      if _end() then return _remember(props.scalar("", true), pos) end
      let col = _col().isize()
      if not inline then
        if (col < parent) or
          ((col == parent) and not (indentless and _indicator('-')))
        then
          return _remember(props.scalar("", true), pos)
        end
        if ((_indent().isize() <= parent) and (col > parent)) or
          ((_indent().isize() < col) and (_mapping() or _indicator('-')))
        then
          _bad("Tab in indentation")?
        end
      end
      if inline and (_indicator('-') or _mapping()) and
        _s.trim(separator, _p).contains("\t")
      then
        _bad("Tab before compact collection")?
      end
      if _indicator('-') then
        if inline and (not compact or (parent < 0)) then
          _bad("Unexpected block sequence")?
        end
        let items = recover iso Array[YamlNode] end
        repeat
          _take()
          items.push(_block(col, depth + 1, true)?)
        until _end() or (_col().isize() != col) or not _indicator('-') end
        let seq = YamlSequence(consume items, props.kind(_Core.seq()), props.a)
        return _remember(seq, pos)
      end
      if _mapping() then
        if inline and (not compact or (parent < 0)) then
          _bad("Unexpected block mapping")?
        end
        return _remember(_map(col, depth, props)?, pos)
      end
      if (_b() == '&') or (_b() == '!') then
        marked = true
        _props(props, false, parent)?
        if (_b() == '\n') or (_b() == '#') or (_b() == 0) then continue end
      end
      if (_b() == '|') or (_b() == '>') then
        return _remember(props.scalar(_literal(parent)?, false), pos)
      end
      let node = _atom(props, parent, depth, false, false)?
      _finish()?
      return _remember(node, pos)
    until false end
    error

  fun ref _remember(node: YamlNode, pos: USize): YamlNode =>
    _positions(node) = pos
    node

  fun ref _implicit(start: USize) ? =>
    let key = _s.trim(start, _p)
    if key.contains("\n") or (key.codepoints() > 1024) then
      _bad("Implicit keys need one line and at most 1024 characters")?
    end

  fun ref _map(col: ISize, depth: USize, props: _Props): YamlNode ? =>
    let pairs = recover iso Array[(YamlNode, YamlNode)] end
    repeat
      let pos = _p
      let explicit = _indicator('?')
      let key =
        if explicit then
          _take()
          _block(col, depth + 1, true, true)?
        elseif _indicator(':') then
          YamlScalar.plain("")
        else
          let start = _p
          let k = _inline(col, depth + 1, false, true)?
          _spaces()
          _implicit(start)?
          if not _indicator(':') then
            _bad("Expected a key on one line")?
          end
          k
        end
      _positions(key) = pos
      let value =
        if _indicator(':') and (not explicit or (_col().isize() == col)) then
          _take()
          _block(col, depth + 1, true, true, explicit)?
        else
          YamlScalar.plain("")
        end
      pairs.push((key, value))
    until _end() or (_col().isize() != col) or _indicator('-') or
      not _mapping()
    end
    YamlMapping(consume pairs, props.kind(_Core.map()), props.a)

  fun ref _inline(parent: ISize, depth: USize, flow: Bool, key: Bool)
    : YamlNode ?
  =>
    let props: _Props = _Props
    let start = _p
    _props(props, flow, parent)?
    _remember(_atom(props, parent, depth, flow, key)?, start)

  fun ref _atom(
    props: _Props,
    parent: ISize,
    depth: USize,
    flow: Bool,
    key: Bool)
    : YamlNode ?
  =>
    if depth > 100 then _bad("Nesting exceeds 100 levels")? end
    match _b()
    | '*' =>
      if (props.a != "") or (props.t != "") then
        _bad("Alias cannot have properties")?
      end
      _take()
      YamlAlias(_name()?)
    | '[' | '{' => _flow(props, parent, depth)?
    | '"' | '\'' => props.scalar(_quoted(parent)?, false)
    else
      if (key and _colon(flow)) or (flow and _delimiter()) then
        return props.scalar("", true)
      end
      props.scalar(_plain(parent, flow, key)?, true)
    end

  fun _delimiter(): Bool =>
    (_b() == ',') or (_b() == '}') or (_b() == ']')

  fun _colon(flow: Bool): Bool =>
    (_b() == ':') and (_sep(_b(1)) or (flow and _Text.flow(_b(1))))

  fun _indent(): USize =>
    let start = _p - _col()
    var i = start
    while _at(i) == ' ' do i = i + 1 end
    i - start

  fun ref _gap(parent: ISize) ? =>
    if _b() == '#' then _bad("Expected space before comment")? end
    let start = _p
    _skip()
    if (_b() != 0) and _s.trim(start, _p).contains("\n") and
      (_indent().isize() <= parent)
    then
      _bad("Underindented flow collection")?
    end

  fun ref _flow(props: _Props, parent: ISize, depth: USize): YamlNode ? =>
    let seq = _take() == '['
    let close: U8 = if seq then ']' else '}' end
    let items = recover iso Array[YamlNode] end
    let pairs = recover iso Array[(YamlNode, YamlNode)] end
    _gap(parent)?
    while _b() != close do
      if _end() or _delimiter() then _bad("Expected flow entry")? end
      let pos = _p
      let explicit = _indicator('?')
      if explicit then
        _take()
        _gap(parent)?
      end
      let start = _p
      let k = _inline(parent, depth + 1, true, true)?

      _gap(parent)?
      _positions(k) = pos
      let pair = _b() == ':'
      if pair or explicit or not seq then
        if seq and not explicit and pair then _implicit(start)? end
        let v =
          if pair then
            _take()
            _gap(parent)?
            _inline(parent, depth + 1, true, false)?
          else
            YamlScalar.plain("")
          end
        if seq then
          items.push(YamlMapping([(k, v)]))
        else
          pairs.push((k, v))
        end
        _gap(parent)?
      else
        items.push(k)
      end
      if _b() == close then break end
      if _b() != ',' then _bad("Expected comma or closing delimiter")? end
      _take()
      _gap(parent)?
    end
    _take()
    if seq then YamlSequence(consume items, props.kind(_Core.seq()), props.a)
    else YamlMapping(consume pairs, props.kind(_Core.map()), props.a)
    end

  fun ref _breaks(): USize =>
    var n: USize = 0
    while _b() == '\n' do
      _take()
      n = n + 1
      _spaces()
    end
    n

  fun ref _plain(parent: ISize, flow: Bool, key: Bool): String ? =>
    match _b()
    | 0 | '#' | ',' | ']' | '}' | '|' | '>' | '%' | '@' | 96 =>
      _bad("Invalid plain scalar")?
    | '?' | '-' | ':' =>
      if _sep(_b(1)) or (flow and _Text.flow(_b(1))) then
        _bad("Unexpected indicator")?
      end
    end
    let out = recover iso String end
    repeat
      let start = _p
      var last = start
      while (_b() != 0) and (_b() != '\n') do
        if (flow and _Text.flow(_b())) or _colon(flow) or
          ((_b() == '#') and _space(_at(_p - 1)))
        then
          break
        end
        if not _space(_take()) then last = _p end
      end
      out.append(_s.trim(start, last))
      if (_b() != '\n') or (key and not flow) then
        _p = last
        break
      end
      let breaks = _breaks()
      if _end() or (_b() == '#') or (_col().isize() <= parent) or
        (flow and (_Text.flow(_b()) or _colon(true)))
      then
        _p = last
        break
      end
      if _indent().isize() <= parent then _bad("Tab in indentation")? end
      if breaks == 1 then out.push(' ')
      else out.append("\n".repeat_str(breaks - 1))
      end
    until false end
    consume out

  fun ref _digits(width: USize): U32 ? =>
    var n: U32 = 0
    var left = width
    while left > 0 do
      let d = _Core.digit(_b())
      if d > 15 then _bad("Expected hex digit")? end
      _take()
      n = (n << 4) + d.u32()
      left = left - 1
    end
    n

  fun ref _hex(width: USize): U32 ? =>
    let n = _digits(width)?
    if (width == 4) and _Encoding.high(n) and _s.at("\\u", _p.isize()) then
      _p = _p + 2
      try return _Encoding.pair(n, _digits(4)?)? end
    end
    if not _Encoding.scalar(n) then
      _bad("Invalid Unicode escape")?
    end
    n

  fun ref _escape(): U32 ? =>
    match _take()
    | '0' => 0
    | 'a' => 7
    | 'b' => 8
    | 't' | '\t' => 9
    | 'n' => 10
    | 'v' => 11
    | 'f' => 12
    | 'r' => 13
    | 'e' => 27
    | ' ' => 32
    | '"' => 34
    | '/' => 47
    | '\\' => 92
    | 'N' => 0x85
    | '_' => 0xA0
    | 'L' => 0x2028
    | 'P' => 0x2029
    | 'x' => _hex(2)?
    | 'u' => _hex(4)?
    | 'U' => _hex(8)?
    else
      _bad("Invalid escape")?
      error
    end

  fun ref _quoted_breaks(parent: ISize): USize ? =>
    let n = _breaks()
    if _indent().isize() <= parent then _bad("Underindented scalar")? end
    n

  fun ref _quoted(parent: ISize): String ? =>
    _outside()?
    let quote = _take()
    let out = recover iso String end
    repeat
      if (_b() == 0) or _marker('-') or _marker('.') then
        _bad("Unclosed quoted scalar")?
      end
      if _b() == quote then
        _take()
        if (quote == '"') or (_b() != quote) then break end
        out.push(_take())
      elseif (_b() == '\\') and (quote == '"') then
        _take()
        if _b() == '\n' then
          out.append("\n".repeat_str(_quoted_breaks(parent)? - 1))
        else
          out.push_utf32(_escape()?)
        end
      elseif _b() == '\n' then
        let n = _quoted_breaks(parent)?
        if n == 1 then out.push(' ') else out.append("\n".repeat_str(n - 1)) end
      elseif _space(_b()) then
        let start = _p
        _spaces()
        if _b() != '\n' then out.append(_s.trim(start, _p)) end
      else
        out.push(_take())
      end
    until false end
    _checked = _p
    consume out

  fun ref _literal(parent: ISize): String ? =>
    let fold = _take() == '>'
    var chomp: U8 = 0
    var indent: USize = 0
    while not _sep(_b()) do
      if ((_b() == '-') or (_b() == '+')) and (chomp == 0) then
        chomp = _take()
      elseif (_b() >= '1') and (_b() <= '9') and (indent == 0) then
        indent = parent.max(0).usize() + (_take() - '0').usize()
      else
        _bad("Invalid block scalar header")?
      end
    end
    _spaces()
    if _b() == '#' then _line() end
    if _b() == 0 then return "" end
    if _take() != '\n' then _bad("Expected line break")? end
    let out = recover iso String end
    var known = indent > 0
    var more = false
    var pending: USize = 0
    var longest: USize = 0
    while not _end() do
      let start = _p
      while _b() == ' ' do _take() end
      let spaces = _p - start
      if ((_b() == '\n') or (_b() == 0)) and
        (not known or (spaces <= indent))
      then
        longest = longest.max(spaces)
        _take()
        pending = pending + 1
        continue
      end
      if (_b() == '\t') and (spaces.isize() <= parent) then
        _bad("Tab in indentation")?
      end
      if not known then
        if spaces.isize() <= parent then break end
        if longest > spaces then _bad("Overindented blank line")? end
        indent = spaces
        known = true
      end
      if spaces < indent then break end
      let extra = (spaces > indent) or (_b() == '\t')
      if fold and not (more or extra) and (out.size() > 0) then
        if pending == 1 then out.push(' ') end
        pending = pending - 1
      end
      out.append("\n".repeat_str(pending))
      _line()
      out.append(_s.trim(start + indent, _p))
      more = extra
      pending =
        if (_take() == '\n') or (spaces == (_p - start)) then 1 else 0 end
    end
    if chomp == '+' then out.append("\n".repeat_str(pending))
    elseif (chomp == 0) and (pending > 0) and (out.size() > 0) then
      out.push('\n')
    end
    _skip()
    consume out
