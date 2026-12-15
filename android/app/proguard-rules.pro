# Preserve annotations and attributes needed by Android WebView JS bridges and reflection
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# Application classes
-keep class com.indiapost.bpmhelper.** { *; }

# Flutter wrapper, embedding, and plugin classes (including jnigen-accessed plugins)
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.embedding.**

# webview_flutter JavaScript channel & Android WebView bridge
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keep class io.flutter.plugins.webviewflutter.** { *; }
-keepclassmembers class io.flutter.plugins.webviewflutter.JavaScriptChannel {
    public void postMessage(java.lang.String);
}

# mobile_scanner / ML Kit Barcode Scanning / CameraX
-keep class dev.steenbakker.mobile_scanner.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode.** { *; }
-keep class com.google.android.libraries.barhopper.** { *; }
-keep class com.google.photos.** { *; }
-keepclassmembers class * extends java.lang.Enum {
    <fields>;
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# printing, share_plus & wakelock_plus plugins
-keep class net.nfet.flutter.printing.** { *; }
-keep class android.print.PdfConvert { *; }
-keep class dev.fluttercommunity.plus.share.** { *; }
-keep class dev.fluttercommunity.plus.wakelock.** { *; }
