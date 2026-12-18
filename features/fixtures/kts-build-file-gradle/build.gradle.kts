gradle.startParameter.excludedTaskNames += "licenseMain"
gradle.startParameter.excludedTaskNames += "licenseTest"

plugins {
    application
    kotlin("jvm") version "2.5.0"
    id ("com.github.hierynomus.license") version "0.16.1"
}

application {
    mainClass.set("hello.HelloWorldKt")
}

dependencies {
    implementation(kotlin("stdlib"))
    testImplementation ("junit:junit:4.11")
    implementation("org.springframework:spring-jdbc:5.0.7.RELEASE")
    implementation("org.postgresql:postgresql:42.2.2")
}

repositories {
    mavenCentral()
}

configure<nl.javadude.gradle.plugins.license.DownloadLicensesExtension> {
    dependencyConfiguration = "runtimeClasspath"
}
