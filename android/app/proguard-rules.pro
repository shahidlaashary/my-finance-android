# Flutter discovers plugin implementations through generated registrant code.
-keep class io.flutter.plugins.** { *; }
-keep class * implements io.flutter.embedding.engine.plugins.FlutterPlugin { *; }

# QVAC uses JNI and runtime capability/model discovery.
-keep class io.tether.** { *; }
-keep class com.tether.** { *; }

# Preserve JNI entry points and metadata used by Kotlin/Java reflection.
-keepclasseswithmembers,includedescriptorclasses class * {
    native <methods>;
}
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# Preserve FFmpeg JNI bindings used by AI Music media processing.
-keep class com.arthenica.** { *; }

# ONNX Runtime JNI and model/session metadata reflection
-keep class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**
