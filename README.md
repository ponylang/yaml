# YAML

Read and write YAML in pure Pony.

## Status

Unreleased. The API can change before the first release.

## Installation

Until the first release, run `corral add /path/to/yaml` with the path to your checkout in place of the versioned command. The version below is a placeholder for the release workflow.

* Install [corral](https://github.com/ponylang/corral)
* `corral add github.com/ponylang/yaml.git --version 0.0.0`
* `corral fetch` to fetch your dependencies
* `use "yaml"` to include this package
* `corral run -- ponyc` to compile your application

## Usage

```pony
use "yaml"

actor Main
  new create(env: Env) =>
    match Yaml.parse("port: 8080")
    | let doc: YamlDocument =>
      try
        let port = doc.lookup(doc.root as YamlMapping, "port")? as YamlScalar
        env.out.print(port.i64()?.string())
      else
        env.err.print("Expected an integer port")
      end
    | let e: YamlError => env.err.print(e.string())
    end
```

Use `YamlScalar("true")` for a string and `YamlScalar.plain("true")` for a Boolean. Pass a node to `YamlDocument` and write the document with `Yaml.emit`. See [examples](examples/) for a complete program.

Use `Yaml.parse_all` and `Yaml.emit_all` for streams. Each document has its own anchors. Use `doc.resolve(node)?` to follow an alias. An alias can point to an ancestor. Check for cycles when you traverse a graph.

## Format and limits

The reader accepts UTF-8 and uses the [YAML 1.2 Core schema](https://yaml.org/spec/1.2.2/#103-core-schema). It reads block and flow collections. The writer uses flow collections and quotes strings. It preserves node order, scalar text, tags and aliases. It discards comments and formatting. Custom tags retain their names. The library does not run constructors or merge mappings for `<<`.

Mapping keys can be nodes. Duplicate keys and cycles through keys cause errors. The library limits nesting and key traversal to 100 levels each. It allows one million node visits per document, including key comparisons. Integer keys can contain up to 4096 bytes. Float key normalization uses a signed 128-bit decimal exponent.

## API Documentation

Run `make docs` for local documentation. The release workflow publishes the [API documentation](https://ponylang.github.io/yaml).
