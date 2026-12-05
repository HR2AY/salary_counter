// swift-tools-version: 5.9
import PackageDescription
let package = Package(name:"PaycheckQuestCore",platforms:[.macOS(.v14)],products:[.library(name:"QuestCore",targets:["QuestCore"])],targets:[.target(name:"QuestCore",path:"Sources",exclude:["App.swift","QuestModel.swift","QuestView.swift","Settings.swift","Doodle.swift","CatAnchor.swift"],sources:["Core.swift","Updates.swift"]),.testTarget(name:"QuestCoreTests",dependencies:["QuestCore"],path:"Tests")])
