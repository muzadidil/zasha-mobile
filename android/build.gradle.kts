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

// Force compileSdk 36 di semua subproject (plugin) — beberapa plugin lama
// (mis. printing 5.13.1) hardcode compileSdkVersion rendah (30) di
// android/build.gradle mereka sendiri, sehingga resource dari androidx
// yang butuh API 31+ (mis. android:attr/lStar) gagal di-link saat release
// build. Override ini menyamakan compileSdk semua plugin dengan compileSdk
// app (flutter.compileSdkVersion = 36 di Flutter SDK ini).
subprojects {
    if (project.name != "app") {
        afterEvaluate {
            if (project.hasProperty("android")) {
                extensions.configure<com.android.build.gradle.BaseExtension> {
                    compileSdkVersion(36)
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
