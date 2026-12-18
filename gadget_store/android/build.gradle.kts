import com.android.build.api.variant.LibraryAndroidComponentsExtension
import java.util.Properties

plugins {
    id("com.android.application") apply false
}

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
    val externalNdk = providers.environmentVariable("GADGET_STORE_NDK_PATH").orNull
    if (externalNdk != null) {
        val revision = Properties().apply {
            file("$externalNdk/source.properties").inputStream().use { load(it) }
        }.getProperty("Pkg.Revision")
        pluginManager.withPlugin("com.android.library") {
            extensions.getByType<LibraryAndroidComponentsExtension>().finalizeDsl {
                it.ndkPath = externalNdk
                it.ndkVersion = revision
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
