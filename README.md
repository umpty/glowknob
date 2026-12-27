<img src=".github/logo.svg" width="72" height="72" alt="">

# glowknob

Sets the resolution, refresh rate and brightness of every display from the menu bar of macOS.

Not released yet.

## Install and update

```sh
curl -fsSL https://raw.githubusercontent.com/umpty/install/main/install.sh | sh -s -- glowknob
```

Run the same command again to update. With Homebrew: `brew install umpty/tap/glowknob` and `brew upgrade`.

## Usage

```sh
glowknob
glowknob umpty
```

```swift
import Glowknob

print(greet("umpty"))
```

## Development

```sh
make check
```

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
