package app.sterm.ssh

import android.app.Application

class StermApplication : Application() {
    private external fun initVerifier()

    override fun onCreate() {
        super.onCreate()
        System.loadLibrary("core_mobile_ffi")
        initVerifier()
    }
}
