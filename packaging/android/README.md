# Android

Requires Android NDK, `rustup target add aarch64-linux-android`, and `cargo-apk2`.

```
cargo install cargo-apk2
cargo apk2 build -p vms-app --target aarch64-linux-android --lib --release --no-default-features --features mobile
```

Min API 26. Activity must remain `android.app.NativeActivity`.
