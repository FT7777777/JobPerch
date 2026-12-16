import Foundation

// scout-tools <command>, run from the top of the repository:
//   discover          grow the shared company list (catalog/catalog.json)
//   probe-companies   find the hiring system for each employer in scripts/probe_list.json
//   probe-boards      check the job boards in scripts/board_candidates.json

switch CommandLine.arguments.dropFirst().first {
case "discover": discover()
case "probe-companies": probeCompanies()
case "probe-boards": probeBoards()
default:
    print("usage: scout-tools discover | probe-companies | probe-boards")
    exit(2)
}
