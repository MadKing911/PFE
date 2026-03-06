import { createBrowserRouter } from "react-router";
import { Root } from "./Root";
import { TableauDeBord } from "./pages/TableauDeBord";
import { LogsICTFCT } from "./pages/LogsICTFCT";
import { AnalyseVisualisation } from "./pages/AnalyseVisualisation";
import { DocumentsDIAG } from "./pages/DocumentsDIAG";
import { DiagnosticFail } from "./pages/DiagnosticFail";
import { Utilisateurs } from "./pages/Utilisateurs";

export const router = createBrowserRouter([
  {
    path: "/",
    Component: Root,
    children: [
      { index: true, Component: TableauDeBord },
      { path: "logs", Component: LogsICTFCT },
      { path: "analyse", Component: AnalyseVisualisation },
      { path: "documents", Component: DocumentsDIAG },
      { path: "diagnostic", Component: DiagnosticFail },
      { path: "utilisateurs", Component: Utilisateurs },
    ],
  },
]);
