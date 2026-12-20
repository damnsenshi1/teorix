# TeoriX release (R8) keep rules.

# WorkManager (pulled in by Google Mobile Ads / Play services) creates its
# Room database reflectively at startup via androidx.startup. R8 full mode
# removed the generated implementation, crashing the app on launch:
#   "Failed to create an instance of androidx.work.impl.WorkDatabase"
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.** { *; }
-dontwarn androidx.work.**

# androidx.startup initializers are referenced only from the manifest.
-keep class * implements androidx.startup.Initializer { <init>(); }
