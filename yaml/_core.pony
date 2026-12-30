primitive _Core
  fun str(): String => "tag:yaml.org,2002:str"
  fun null_tag(): String => "tag:yaml.org,2002:null"
  fun boolean(): String => "tag:yaml.org,2002:bool"
  fun int(): String => "tag:yaml.org,2002:int"
  fun float(): String => "tag:yaml.org,2002:float"
  fun seq(): String => "tag:yaml.org,2002:seq"
  fun map(): String => "tag:yaml.org,2002:map"

  fun digit(b: U8): U8 =>
    if (b >= '0') and (b <= '9') then b - '0'
    elseif (b >= 'a') and (b <= 'f') then (b - 'a') + 10
    elseif (b >= 'A') and (b <= 'F') then (b - 'A') + 10
    else 255
    end

  fun resolve(s: String): String =>
    match s
    | "" | "~" | "null" | "Null" | "NULL" => null_tag()
    | "true" | "True" | "TRUE" | "false" | "False" | "FALSE" => boolean()
    else
      if s.at("0o") or s.at("0x") then
        let base: U8 = if s.at("0o") then 8 else 16 end
        if s.size() == 2 then return str() end
        for b in s.trim(2).values() do
          if digit(b) >= base then return str() end
        end
        int()
      elseif _decimal(s, false) then int()
      elseif is_float(s) then float()
      else str()
      end
    end

  fun is_float(s: String): Bool =>
    match s
    | ".nan" | ".NaN" | ".NAN" => true
    else
      let n = if s.at("+") or s.at("-") then s.trim(1) else s end
      (n == ".inf") or (n == ".Inf") or (n == ".INF") or _decimal(s, true)
    end

  fun _decimal(s: String, floating: Bool): Bool =>
    var digits = false
    var dot = false
    var exponent = false
    var sign = true
    for b in s.values() do
      if digit(b) < 10 then digits = true
      elseif sign and ((b == '+') or (b == '-')) then None
      elseif not floating then return false
      elseif (b == '.') and not (dot or exponent) then dot = true
      elseif ((b == 'e') or (b == 'E')) and digits and not exponent then
        exponent = true
        digits = false
        sign = true
        continue
      else return false
      end
      sign = false
    end
    digits

  fun integer(s: String): String ? =>
    if s.at("0x") or s.at("0o") then
      // Decimal digits, least significant first, avoid machine word overflow.
      let base: U8 = if s.at("0o") then 8 else 16 end
      let digits = Array[U8]
      for b in s.trim(2).values() do
        var carry = digit(b)
        for i in digits.keys() do
          let n = (digits(i)? * base) + carry
          digits(i)? = n % 10
          carry = n / 10
        end
        while carry > 0 do
          digits.push(carry % 10)
          carry = carry / 10
        end
      end
      if digits.size() == 0 then return "0" end
      let out = recover iso String end
      while digits.size() > 0 do out.push('0' + digits.pop()?) end
      consume out
    else
      let n = s.clone()
      n.lstrip("+-0")
      if n.size() == 0 then return "0" end
      if s.at("-") then n.unshift('-') end
      consume n
    end

  fun canonical(s: YamlScalar): String ? =>
    let t = s.yaml_tag
    if t == null_tag() then return "" end
    if t == boolean() then return s.text.lower() end
    if t == int() then return integer(s.text)? end
    if t != float() then return s.text end
    let parts: Array[String] val = s.text.split("eE")
    let mantissa = parts(0)?
    let digits = mantissa.clone()
    digits.lstrip("+-")
    let scale =
      try mantissa.size() - (mantissa.find(".")?.usize() + 1) else USize(0) end
    digits.remove(".")
    digits.lstrip("0")
    if digits.size() == 0 then return "0" end
    let size = digits.size()
    digits.rstrip("0")
    let power: I128 =
      if parts.size() > 1 then integer(parts(1)?)?.i128()? else 0 end
    let offset = (size - digits.size()).i128() - scale.i128()
    if mantissa.at("-") then digits.unshift('-') end
    let result: String = consume digits
    (let adjusted, let overflow) = power.addc(offset)
    if overflow then error end
    result.lower() + "e" + adjusted.string()
