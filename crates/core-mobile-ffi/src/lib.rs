pub mod api;
pub mod error;
mod frb_generated;
pub mod mobile_verifier;
pub mod runtime;
pub mod types;

#[cfg(target_os = "android")]
#[jni::jni_mangle("app.sterm.ssh.StermApplication")]
pub fn init_verifier<'local>(
    mut env: jni::EnvUnowned<'local>,
    application: jni::objects::JObject<'local>,
) {
    env.with_env(|env| rustls_platform_verifier::android::init_with_env(env, application))
        .resolve::<jni::errors::ThrowRuntimeExAndDefault>();
}
