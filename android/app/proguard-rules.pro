# CRITICAL: Keep ProtoLogNative and ProtoLog classes for AGP 9.3.1 / Gradle 9.5 native registration
# These classes are used for native plugin registration and must not be stripped under any circumstances
-keep class com.android.internal.protolog.ProtoLogNative { *; }
-keep class com.android.internal.protolog.ProtoLog { *; }
-keepclassmembers class com.android.internal.protolog.ProtoLogNative { *; }
-keepclassmembers class com.android.internal.protolog.ProtoLog { *; }

# Ensure native plugin registration classes are always kept
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.embedding.android.** { *; }

# Keep all Android internal protolog classes that AGP 9.3.1 needs
-keep class com.android.internal.protolog.** { *; }

# Keep all classes related to native plugin registration
-keepclassmembers class * {
    native *;
}

# Keep Flutter engine and embedding classes required for native plugin registration
-keep class io.flutter.embedding.engine.FlutterEngine { *; }
-keep class io.flutter.embedding.engine.controller.FlutterView { *; }
-keep class io.flutter.embedding.engine.plugins.platform.PlatformViewFactory { *; }
-keep class io.flutter.embedding.engine.plugins.platform.DefaultPlatformViewFactory { *; }

# Keep Dart runtime and isolate classes
-keep class DartVm { *; }
-keep class DartIsolate { *; }
-keep class DartEntrypoint { *; }

# Keep java.lang classes that Flutter relies on
-keep class java.lang.Object { *; }
-keep class java.lang.String { *; }
-keep class java.lang.Class { *; }
-keep class java.lang.reflect.Method { *; }
-keep class java.lang.reflect.Field { *; }

# Keep kotlin classes
-keep class kotlin.** { *; }
-keep class org.jetbrains.** { *; }

# Keep android runtime classes
-keep class android.runtime.** { *; }
-keep class libcore.** { *; }

# Keep ProtoLog native plugin registration classes for AGP 9.3.1 / Gradle 9.5
# These classes are used for native plugin registration and must not be stripped
-keep class com.android.internal.protolog.** { *; }
-keepclassmembers class com.android.internal.protolog.** { *; }

# Keep material design and annotation classes
-keep class androidx.appcompat.** { *; }
-keep class androidx.material.** { *; }
-keep class androidx.annotation.** { *; }

# Keep java.util and java.util.concurrent classes
-keep class java.util.** { *; }
-keep class java.util.concurrent.** { *; }

# Prevent warnings from Flutter and Android plugin packages
-dontwarn io.flutter.**
-dontwarn io.flutter.plugins.**
-dontwarn com.android.internal.protolog.**
-dontwarn com.example.cold_storage_wms.**

# Optimization controls for AGP 9.3.1 / Gradle 9.5
# These classes must NOT be optimized or renamed
-dontoptimize
-dontshrink