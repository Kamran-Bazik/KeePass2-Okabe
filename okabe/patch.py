"""Apply the Okabe changes to an extracted KeePass 2.62 source tree. Usage: python -I okabe/patch.py <src>
Every edit must match exactly once, otherwise the build stops."""
import pathlib
import sys

root = pathlib.Path(sys.argv[1])


def edit(name, old, new):
    p = root / name
    data = p.read_bytes()
    old_b = old.replace("\n", "\r\n").encode("utf-8")
    new_b = new.replace("\n", "\r\n").encode("utf-8")
    found = data.count(old_b)
    if found != 1:
        sys.exit(f"PATCH FAILED: {name}: expected 1 match, found {found}")
    p.write_bytes(data.replace(old_b, new_b))
    print("patched", name)


# 1. No update check at start and no "enable the update check?" question.
#    The signature key stays registered, because Help > Check for Updates (a click) still uses it.
edit("KeePass/Util/UpdateCheckEx.cs",
     """			if(Program.Config.Application.Start.CheckForUpdateConfigured) return;

			// If the user has manually enabled""",
     """			// Okabe: never ask, never enable
			Program.Config.Application.Start.CheckForUpdate = false;
			Program.Config.Application.Start.CheckForUpdateConfigured = true;
			if(Program.Config.Application.Start.CheckForUpdateConfigured) return;

			// If the user has manually enabled""")
edit("KeePass/Forms/MainForm.cs",
     """			UpdateCheckEx.EnsureConfigured(this);
			if(Program.Config.Application.Start.CheckForUpdate)
				UpdateCheckEx.Run(false, null);
""",
     """			UpdateCheckEx.EnsureConfigured(this); // Okabe: no automatic update check
""")
edit("KeePass/Forms/OptionsForm.cs",
     """			m_cdxAdvanced.CreateItem(Program.Config.Application.Start, "CheckForUpdate",
				lvg, KPRes.CheckForUpdAtStart);
""", "")

# 2. Say in Help > About that this is not the author's build.
edit("KeePass/Forms/AboutForm.cs",
     """				sb.Append(" - Dev.");
""",
     """				sb.Append(" - Okabe, unofficial");
""")

# 3. No signing key at all: neither the author's (secret) nor the dummy one from the source zip.
edit("KeePass/KeePass_N48.csproj",
     "<SignAssembly>true</SignAssembly>", "<SignAssembly>false</SignAssembly>")
edit("KeePass/KeePass_N48.csproj",
     " /compiler:/keycontainer:VS_KEY_8C26407DBC890166 /compiler:/delaysign-</PostBuildEvent>",
     "</PostBuildEvent>")
