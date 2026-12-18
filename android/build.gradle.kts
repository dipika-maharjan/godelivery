
allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// file_picker 11.x skips the Kotlin plugin on AGP 9+ and relies on AGP's built-in
// Kotlin, which gradle.properties disables (android.builtInKotlin=false). Without
// this its Kotlin sources never compile and GeneratedPluginRegistrant fails.
// Remove once file_picker can be upgraded (>=12 needs win32 6, blocked by
// galli_maps_package -> share_plus ^12).
subprojects {
    if (name == "file_picker") {
        pluginManager.withPlugin("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
            tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
                compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            }
        }
    }
}

// otp_autofill hardcodes compileSdk 33, but its AndroidX deps need >=34 and AGP 9
// enforces that for library modules too. Pin to 34 (36 breaks its Kotlin on new nullability annotations). Override after the plugin's own config runs.
subprojects {
    if (name == "otp_autofill") {
        pluginManager.withPlugin("com.android.library") {
            extensions.configure<com.android.build.api.variant.LibraryAndroidComponentsExtension> {
                finalizeDsl { it.compileSdk = 34 }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
