# ZEGOCLOUD
-keep class **.zego.** { *; }
-keep class im.zego.** { *; }
-keep class com.zego.** { *; }
-dontwarn **.zego.**

# Flutter Secure Storage / Biometric / Notifications
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class androidx.security.crypto.** { *; }
-keep class io.flutter.plugins.localauth.** { *; }
-keep class androidx.biometric.** { *; }
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.google.gson.** { *; }

# Syncfusion PDF / native renderers
-keep class com.syncfusion.** { *; }
-dontwarn com.syncfusion.**

# Keep Google Sign-In
-keep class com.google.android.gms.auth.** { *; }
-keep class io.flutter.plugins.googlesignin.** { *; }
