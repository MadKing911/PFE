import { LucideIcon } from "lucide-react";

interface StatCardProps {
  title: string;
  value: string | number;
  sub?: string;
  icon: LucideIcon;
  iconColor: string;
  iconBg: string;
  badge?: { label: string; color: string };
  trend?: { value: number; positive: boolean };
}

export function StatCard({ title, value, sub, icon: Icon, iconColor, iconBg, badge, trend }: StatCardProps) {
  return (
    <div className="bg-slate-900 border border-slate-800 rounded-xl p-5 flex flex-col gap-3">
      <div className="flex items-start justify-between">
        <div>
          <p className="text-slate-400 text-sm">{title}</p>
          <p className="text-white text-2xl font-bold mt-1">{value}</p>
          {sub && <p className="text-slate-500 mt-0.5" style={{ fontSize: "0.72rem" }}>{sub}</p>}
        </div>
        <div className={`w-10 h-10 rounded-xl flex items-center justify-center ${iconBg}`}>
          <Icon className={`w-5 h-5 ${iconColor}`} />
        </div>
      </div>
      {(badge || trend) && (
        <div className="flex items-center gap-2">
          {badge && (
            <span className={`text-xs px-2 py-0.5 rounded-full font-medium ${badge.color}`}>{badge.label}</span>
          )}
          {trend && (
            <span className={`text-xs font-medium ${trend.positive ? "text-green-400" : "text-red-400"}`}>
              {trend.positive ? "▲" : "▼"} {Math.abs(trend.value)}% ce mois
            </span>
          )}
        </div>
      )}
    </div>
  );
}
