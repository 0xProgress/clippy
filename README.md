# clippy

Copy a folder's text files to your clipboard as one Markdown document, respecting `.gitignore` and skipping binaries. Needs `wl-copy`, `xclip`, or `xsel` on Linux (plus `bash` and `git` for ignore filtering).

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/0xProgress/clippy/main/install.sh | sh
```

Or manually:

```bash
git clone https://github.com/0xProgress/clippy.git
cd clippy
mkdir -p ~/.local/bin
cp clippy.sh ~/.local/bin/clippy
chmod +x ~/.local/bin/clippy
```

## Usage

```bash
clippy                    # current folder
clippy ~/other            # another folder
clippy -v                 # show skipped files and reasons (and ignored count)
clippy --include-ignored  # include ignored files
clippy --stdout           # print instead of copying
```

## Output

````markdown
# some-project

> **12** file(s) · copied 2026-12-23 01:58 · from `/home/you/some-project`

## Contents

- [`README.md`](#readme-md)
- [`src/main.py`](#src-main-py)

---

## <a id="readme-md"></a>`README.md`

```md
...file contents...
```
````

## License

MIT. See [LICENSE](./LICENSE).

> Found it useful? A star helps.
