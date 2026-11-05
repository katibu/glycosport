# The Garmin Connect IQ companion SDK talks to Garmin Connect through AIDL, parcelables and reflection: keep it whole.
-keep class com.garmin.** { *; }
-keep interface com.garmin.** { *; }
-dontwarn com.garmin.**
