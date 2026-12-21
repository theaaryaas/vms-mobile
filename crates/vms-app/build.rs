use std::collections::HashMap;
use std::path::PathBuf;

fn main() {
    let manifest = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let config = slint_build::CompilerConfiguration::new().with_library_paths(HashMap::from([(
        "material".into(),
        manifest.join("../../third_party/material/material.slint"),
    )]));
    slint_build::compile_with_config(manifest.join("../../ui/app.slint"), config).unwrap();
}
