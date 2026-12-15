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
