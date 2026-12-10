# google_mlkit_text_recognition references every script's recognizer, but the
# app only bundles the Latin one. Tell R8 the other scripts are intentionally absent.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
