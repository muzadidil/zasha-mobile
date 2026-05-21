# Flutter wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }
-dontwarn io.flutter.embedding.**

# SLF4J (transitive dari beberapa SDK, mis. pusher)
-dontwarn org.slf4j.**
-dontwarn org.slf4j.impl.StaticLoggerBinder

# Firebase
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**

# Riverpod / Reflection-based generated code
-keep class **.*Provider { *; }
