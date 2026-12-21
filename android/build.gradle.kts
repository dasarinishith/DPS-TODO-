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

// file_picker 11.x skips applying org.jetbrains.kotlin.android on AGP 9+
// assuming built-in Kotlin is enabled, but gradle.properties sets
// android.builtInKotlin=false. Apply it when com.android.library is applied
// (during configuration, not afterEvaluate) so FilePickerPlugin.kt compiles.
subprojects {
    if (project.name == "file_picker") {
        project.pluginManager.withPlugin("com.android.library") {
            if (!project.plugins.hasPlugin("org.jetbrains.kotlin.android")) {
                project.plugins.apply("org.jetbrains.kotlin.android")
                project.extensions.configure<org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension> {
                    compilerOptions {
                        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
                    }
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
