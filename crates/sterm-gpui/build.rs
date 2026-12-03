fn main() {
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("windows") {
        println!("cargo:rerun-if-changed=assets/shellcat.rc");
        println!("cargo:rerun-if-changed=assets/shellcat.ico");
        embed_resource::compile_for("assets/shellcat.rc", ["sterm-gpui"], embed_resource::NONE)
            .manifest_required()
            .expect("failed to embed Shellcat executable icon");
    }
}
