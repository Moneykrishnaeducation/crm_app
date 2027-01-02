# Keep application entry points and Flutter plugin-facing classes.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }

# The Flutter embedding includes optional deferred-component hooks. This app
# does not configure deferred components, and Feature Delivery 2.x uses the
# Google Play Services Task API instead of these legacy Play Core task types.
-dontwarn com.google.android.play.core.tasks.**

# Obfuscate and compact remaining Java/Kotlin classes in release builds.
-repackageclasses 'o'
-allowaccessmodification

# Strip verbose debug logging in release builds.
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
