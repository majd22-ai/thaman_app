# Keep Flutter embedding & custom MainActivity MethodChannel safe under R8
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class com.example.thaman_app.MainActivity { *; }
-dontwarn com.google.android.play.core.**
