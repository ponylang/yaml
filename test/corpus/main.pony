use "../../yaml"
use "files"
use c = "collections"

actor \nodoc\ Main
  new create(env: Env) =>
    let auth = FileAuth(env.root)
    let paths = c.Set[String]
    var accepted: USize = 0
    var rejected: USize = 0
    var duplicates: USize = 0
    for (i, path) in env.args.pairs() do
      if i == 0 then continue end
      let check: _Case = _Case
      try
        if paths.contains(path) then error end
        paths.set(path)
        check.run(auth, path)?
        if check.duplicate then duplicates = duplicates + 1
        elseif check.invalid then rejected = rejected + 1
        else accepted = accepted + 1
        end
      else
        env.err.print(path + " failed at " + check.stage)
        env.exitcode(1)
      end
    end
    env.out.print(accepted.string() + " round trips, " + rejected.string() +
      " invalid inputs, " + duplicates.string() + " duplicate keys")
    if (accepted != 306) or (rejected != 94) or (duplicates != 2) then
      env.err.print("Expected 306 round trips, 94 errors and 2 duplicate keys")
      env.exitcode(1)
    end

class \nodoc\ _Case
  var stage: String = "fixture"
  var invalid: Bool = false
  var duplicate: Bool = false

  fun ref run(auth: FileAuth, path: String) ? =>
    let dir = FilePath(auth, Path.dir(path))
    let source = _read(dir.join("in.yaml")?)?
    invalid = dir.join("error")?.exists()
    // The event suite permits duplicate keys at the syntax layer. A YAML
    // mapping cannot contain the same key twice after alias resolution.
    duplicate = (path == "./2JQS/in.yaml") or (path == "./X38W/in.yaml")
    stage = "parse"
    match \exhaustive\ Yaml.parse_all(source)
    | let e: YamlError =>
      if duplicate and (e.message == "Duplicate key") then return end
      if invalid then return end
      stage = e.string()
      error
    | let docs: Array[YamlDocument] val =>
      if invalid or duplicate then
        stage = "unexpected acceptance"
        error
      end
      let expected = _read(dir.join("test.event")?)?
      let events: Array[String] val = expected.split("\n")
      _compare("input", docs, events)?
      stage = "flow output"
      let flow = Yaml.emit_all(docs) as String
      _compare(stage, Yaml.parse_all(flow) as Array[YamlDocument] val, events)?
      stage = "block output"
      let block = YamlBlock.emit_all(docs) as String
      _compare(stage, Yaml.parse_all(block) as Array[YamlDocument] val, events)?
    end

  fun _read(path: FilePath): String ? =>
    let file = OpenFile(path) as File
    let size = file.size()
    let text: String = file.read_string(size)
    file.dispose()
    if text.size() != size then error end
    text

  fun ref _compare(
    label: String,
    docs: Array[YamlDocument] val,
    events: Array[String] val)
    ?
  =>
    let check: _Events = _Events(events)
    try
      check.stream(docs)?
    else
      stage = label + " at event " + check.index.string()
      error
    end
