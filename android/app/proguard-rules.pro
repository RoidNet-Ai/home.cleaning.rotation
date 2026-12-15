# Flutter embedding and plugins provide their own consumer rules.
# Keep reflection-instantiated classes R8 must not strip (the
# securityplusprep crash: WorkManager WorkDatabase_Impl was removed).
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class io.flutter.** { *; }
-keep class com.revenuecat.** { *; }
-keep class com.google.android.gms.ads.** { *; }
-dontwarn androidx.work.**
-dontwarn com.google.android.play.core.**

# Unity mediation adapter (ads.md) + local notifications reflection.
-keep class com.unity3d.ads.** { *; }
-keep class com.unity3d.services.** { *; }
-keep class com.google.ads.mediation.unity.** { *; }
-keep interface com.google.ads.mediation.unity.** { *; }
-dontwarn com.unity3d.ads.**
-dontwarn com.unity3d.services.**
-dontwarn com.google.ads.mediation.unity.**
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**
-keep class androidx.startup.** { *; }
