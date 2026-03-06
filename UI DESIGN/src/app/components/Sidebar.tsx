import { NavLink } from "react-router";
import {
  LayoutDashboard,
  FileText,
  BarChart2,
  FolderOpen,
  AlertTriangle,
  Users,
  CircuitBoard,
  ChevronRight,
} from "lucide-react";

const navItems = [
  { to: "/", label: "Tableau de bord", icon: LayoutDashboard, end: true },
  { to: "/logs", label: "Logs ICT/FCT", icon: FileText, end: false },
  { to: "/analyse", label: "Analyse & Visualisation", icon: BarChart2, end: false },
  { to: "/documents", label: "Documents DIAG", icon: FolderOpen, end: false },
  { to: "/diagnostic", label: "Diagnostic Fail", icon: AlertTriangle, end: false },
  { to: "/utilisateurs", label: "Utilisateurs", icon: Users, end: false },
];

interface SidebarProps {
  open: boolean;
}

export function Sidebar({ open }: SidebarProps) {
  return (
    <aside
      className="flex flex-col bg-slate-900 border-r border-slate-800 transition-all duration-300 overflow-hidden flex-shrink-0"
      style={{ width: open ? 248 : 0, minWidth: open ? 248 : 0 }}
    >
      {/* Logo */}
      <div className="flex items-center gap-3 px-5 py-5 border-b border-slate-800">
        <div className="w-9 h-9 rounded-xl bg-blue-600 flex items-center justify-center flex-shrink-0">
          <CircuitBoard className="w-5 h-5 text-white" />
        </div>
        <div>
          <span className="font-bold text-white whitespace-nowrap text-sm tracking-wide">ICT LogDiag</span>
          <p className="text-slate-500 whitespace-nowrap" style={{ fontSize: "0.62rem" }}>Test & Diagnostic Platform</p>
        </div>
      </div>

      {/* Nav */}
      <nav className="flex-1 px-3 py-5 space-y-0.5 overflow-y-auto">
        <p className="px-3 mb-3 text-slate-500 uppercase tracking-widest" style={{ fontSize: "0.6rem" }}>
          Navigation
        </p>
        {navItems.map(({ to, label, icon: Icon, end }) => (
          <NavLink
            key={to}
            to={to}
            end={end}
            className={({ isActive }) =>
              `group flex items-center justify-between gap-3 px-3 py-2.5 rounded-lg transition-all duration-150 whitespace-nowrap ${
                isActive
                  ? "bg-blue-600 text-white shadow-lg shadow-blue-900/30"
                  : "text-slate-400 hover:bg-slate-800 hover:text-slate-100"
              }`
            }
          >
            {({ isActive }) => (
              <>
                <div className="flex items-center gap-3">
                  <Icon className="w-4 h-4 flex-shrink-0" />
                  <span className="text-sm">{label}</span>
                </div>
                {isActive && <ChevronRight className="w-3.5 h-3.5 opacity-60" />}
              </>
            )}
          </NavLink>
        ))}
      </nav>

      {/* User info */}
      <div className="px-3 py-4 border-t border-slate-800">
        <div className="flex items-center gap-3 px-3 py-2 rounded-lg bg-slate-800/60">
          <div className="w-8 h-8 rounded-full bg-blue-600 flex items-center justify-center flex-shrink-0">
            <span className="text-xs text-white font-semibold">TA</span>
          </div>
          <div className="overflow-hidden">
            <p className="text-sm text-slate-200 whitespace-nowrap truncate font-medium">Tech. Admin</p>
            <p className="text-slate-500 whitespace-nowrap truncate" style={{ fontSize: "0.68rem" }}>Administrateur</p>
          </div>
        </div>
      </div>
    </aside>
  );
}
