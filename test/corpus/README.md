# YAML Test Suite

Run the corpus checks from the repository root. Use a checkout of the [YAML Test Suite](https://github.com/yaml/yaml-test-suite) data branch at the same revision as the PR workflow.

```sh
git clone --branch data https://github.com/yaml/yaml-test-suite build/yaml-test-suite
git -C build/yaml-test-suite checkout 6ad3d2c62885d82fc349026c136ef560838fdf3d
make corpus config=debug SUITE=build/yaml-test-suite
```

The runner checks 402 inputs. It expects parse errors for 94 malformed inputs. Two syntax fixtures contain duplicate keys. In `2JQS` both keys are null. In `X38W` an alias repeats a sequence key. `Yaml.parse_all` rejects both mappings.

For the other 306 inputs, the runner compares each document with the expected events. It repeats the comparison after writing and reading each stream in flow and block styles. It checks document boundaries, collection order, scalar text, tags, anchors and alias names. The event files omit implicit tags. The runner uses the library's Core resolver for plain scalars. The unit tests check the resolver separately.
