# Names accessed through package:jni by the Android Dart frame processor.
-keep class com.cloudwebrtc.webrtc.FlutterWebRTCPlugin { public *; }
# ScreenPlayback shares the video capturer's single consented projection.
-keepclassmembers class com.cloudwebrtc.webrtc.FlutterWebRTCPlugin { *** methodCallHandler; }
-keepclassmembers class com.cloudwebrtc.webrtc.MethodCallHandlerImpl { *** getUserMediaImpl; }
-keepclassmembers class com.cloudwebrtc.webrtc.OrientationAwareScreenCapturer { *** mediaProjection; }
-keep class com.cloudwebrtc.webrtc.LocalTrack { *; }
-keep class com.cloudwebrtc.webrtc.video.LocalVideoTrack** { *; }
-keep interface org.webrtc.RefCounted { *; }
-keep class org.webrtc.VideoFrame** { *; }
-keep class org.webrtc.JavaI420Buffer { *; }
-keep class org.webrtc.YuvHelper { *; }
-keep class com.google.mediapipe.** { *; }

# Optional profiling and graph templates are absent from tasks-vision 0.10.35.
# The app uses the packaged task graphs and never invokes these APIs.
-dontwarn com.google.auto.value.extension.memoized.Memoized
-dontwarn com.google.mediapipe.proto.CalculatorProfileProto$CalculatorProfile
-dontwarn com.google.mediapipe.proto.GraphTemplateProto$CalculatorGraphTemplate

-keep class com.sun.jna.** { *; }
-keep class org.vosk.** { *; }

# Flogger resolves its caller by examining the stack when Graph initializes.
# Inlining its caller finder makes release-only initialization fail from JNI.
-keep class com.google.common.flogger.** { *; }

# GeneratedMessageLite looks up the original field names when serializing
# MediaPipe task graph options (including protobuf.Any.typeUrl_).
-keep class * extends com.google.protobuf.GeneratedMessageLite { *; }
-keep class com.google.protobuf.** { *; }
