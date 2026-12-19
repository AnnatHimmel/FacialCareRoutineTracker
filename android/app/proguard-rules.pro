# ML Kit discovers registrars by manifest class name and invokes their constructors reflectively.
-keep class com.google.mlkit.** implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
}
