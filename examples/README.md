# Examples

Each subdirectory contains a Pony program. Run `make build-examples` to compile the examples.

## [round-trip](round-trip/)

Reads bytes with `Yaml.parse_bytes`. Gets a port with `YamlDocument.lookup` and `YamlScalar.i64`. Builds a new mapping with the next port and writes it with `YamlBlock.emit`. The name stays a string even though its text is `true`.
