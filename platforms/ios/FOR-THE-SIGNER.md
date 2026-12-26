# Signing this app for someone else's iPad

You need a Mac with Xcode 15.4 or later and a paid Apple Developer Program account. You do not
have to share your account or password, and nothing is uploaded to the App Store.

1. Ask for the iPad's **UDID** and add it at
   <https://developer.apple.com/account/resources/devices/list>.
2. Sign in to Xcode: Settings > Accounts.
3. Install Rust, which builds the typing engine: `curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh`
   Then open a new Terminal window.
4. In this folder, run the following with your Team ID (developer.apple.com > Membership details)
   and an identifier of your own:

   ```
   bash scripts/export-adhoc.sh ABCDE12345 com.yourname.kalastamil
   ```

5. Send back the `.ipa` file it names at the end. It works only on the registered iPad, for up to a
   year. To renew it, run step 4 again.

What you are signing: a Tamil keyboard. It has no network access, asks for no permissions and does
not request Full Access. The whole source is `App/`, `Keyboard/`, `../macos/Sources/Engine.swift`
and `../../core/`.
