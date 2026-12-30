class _Props
  var t: String = ""
  var a: String = ""

  fun kind(default: String): String =>
    if (t == "") or (t == "!") then default else t end

  fun scalar(s: String, plain: Bool): YamlScalar =>
    if plain and (t == "") then YamlScalar.plain(s, a)
    else YamlScalar(s, kind(_Core.str()), a)
    end
