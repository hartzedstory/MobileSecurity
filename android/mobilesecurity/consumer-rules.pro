# MobileSecurity reads android.os.SystemProperties reflectively to check build
# properties. The class lives in the framework, not in the app, so R8 has nothing
# to strip here — this rule only documents the dependency and keeps the library's
# own public surface intact for consumers that run aggressive shrinking.
-keep public class com.ducna.mobilesecurity.** { public *; }
-keepclassmembers enum com.ducna.mobilesecurity.integrity.** { *; }
