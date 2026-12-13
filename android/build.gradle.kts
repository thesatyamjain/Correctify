allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val customBuildDir = System.getenv("CORRECTIFY_BUILD_DIR")?.trim()?.takeIf { it.isNotBlank() }?.let { file(it) }
val rootBuildDir: File = customBuildDir ?: rootProject.layout.buildDirectory.dir("../../build").get().asFile
rootBuildDir.mkdirs()

rootProject.layout.buildDirectory.set(rootBuildDir)

subprojects {
    project.layout.buildDirectory.set(File(rootBuildDir, project.name))
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
