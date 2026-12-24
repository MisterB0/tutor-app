# Flutter adds this file to the release build automatically.

# LiteRT-LM looks up its Kotlin classes by name from native code and ships no
# rules of its own. Without this no model loads in a release build.
-keep class com.google.ai.edge.litertlm.** { *; }

# The model's tools are found through reflection on their annotations.
-keep class com.misterb0.tutor.*Tool { *; }
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod
-keep class kotlin.Metadata { *; }
