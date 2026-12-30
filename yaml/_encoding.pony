primitive _Encoding
  fun decode(bytes: Array[U8] val): (String | YamlError) =>
    let source = String.from_array(bytes)
    (let width, let little) = _format(source)
    if width == 1 then return source end

    let out = recover iso String end
    var pos: USize = 0
    var valid = true
    try
      while pos < bytes.size() do
        var u = _unit(bytes, pos, width, little)?
        pos = pos + width
        if (width == 2) and high(u) then
          u = pair(u, _unit(bytes, pos, width, little)?)?
          pos = pos + width
        end
        if not scalar(u) then error end
        out.push_utf32(u)
      end
    else
      valid = false
    end
    let text: String = consume out
    if valid then return text end
    _Reader(text).input_error("Invalid Unicode encoding")

  fun _format(s: String): (USize, Bool) =>
    // YAML 1.2.2 section 5.2. Test four-byte patterns before their prefixes.
    try
      (let a, let b) = (s(0)?, s(1)?)
      if s.size() >= 4 then
        (let c, let d) = (s(2)?, s(3)?)
        if (a == 0) and (b == 0) and
          ((c == 0) or ((c == 0xFE) and (d == 0xFF)))
        then
          return (4, false)
        end
        if (c == 0) and (d == 0) and
          ((b == 0) or ((a == 0xFF) and (b == 0xFE)))
        then
          return (4, true)
        end
      end
      if (a == 0) or ((a == 0xFE) and (b == 0xFF)) then return (2, false) end
      if (b == 0) or ((a == 0xFF) and (b == 0xFE)) then return (2, true) end
    end
    (1, false)

  fun _unit(data: Array[U8] val, pos: USize, width: USize, little: Bool)
    : U32 ?
  =>
    var result: U32 = 0
    var i: USize = 0
    while i < width do
      let offset = if little then width - i - 1 else i end
      result = (result << 8) or data(pos + offset)?.u32()
      i = i + 1
    end
    result

  fun scalar(u: U32): Bool =>
    (u <= 0x10FFFF) and ((u < 0xD800) or (u > 0xDFFF))

  fun high(u: U32): Bool => (u >= 0xD800) and (u <= 0xDBFF)

  fun pair(first: U32, second: U32): U32 ? =>
    if (second < 0xDC00) or (second > 0xDFFF) then error end
    0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00)
