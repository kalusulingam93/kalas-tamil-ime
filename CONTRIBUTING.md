# Contributing

Thank you for helping. You can write in Tamil or English.

## Reporting a problem

Open an [issue](https://github.com/kalusulingam93/kalas-tamil-ime/issues) and say:

1. The device and its version (for example Windows 11, Android 14)
2. The application you were typing in (Word, Excel, WhatsApp and so on)
3. The keys you pressed, in order
4. What appeared, and what you expected

Please do not post office or personal information.

You do not need to write code to help: trying the tests in
[docs/TEST-MATRIX.md](docs/TEST-MATRIX.md) on a real device is just as useful.

## Changing the code

1. For anything large, open an issue first.
2. Fork the repository and make a branch.
3. Keep platform code out of `core/engine`. Keys and combinations belong in
   `layout/tamil-old-typewriter.json`, not in code.
4. Add a test for a change in typing behaviour, then run what the automatic check runs:

   ```
   cargo test --workspace --locked
   cargo clippy --workspace --all-targets --locked -- -D warnings
   python3 tools/keychart.py
   ```

5. Commit any change the last command makes in `docs`, and open a pull request.

Building each app is described in [docs/BUILD.md](docs/BUILD.md). Never commit signing keys or passwords.

By contributing you agree that your work is released under the [MIT License](LICENSE).
