use "../../yaml"

actor Main
  new create(env: Env) =>
    let input = "port: 8080\nname: 'true'\n".array()
    match \exhaustive\ Yaml.parse_bytes(input)
    | let e: YamlError => env.err.print(e.string())
    | let doc: YamlDocument =>
      try
        let settings = doc.root as YamlMapping
        let port = doc.lookup(settings, "port")? as YamlScalar
        let name = doc.lookup(settings, "name")?
        let next = YamlScalar.plain((port.i64()? + 1).string())
        let pairs: Array[(YamlNode, YamlNode)] val =
          [
            (YamlScalar("port"), next)
            (YamlScalar("name"), name)
          ]
        let output = YamlMapping(pairs)
        match \exhaustive\ YamlBlock.emit(YamlDocument(output))
        | let text: String => env.out.write(text)
        | let e: YamlError => env.err.print(e.string())
        end
      else
        env.err.print("Expected a name and an integer port")
      end
    end
