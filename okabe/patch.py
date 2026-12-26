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

# 4. The exe file is KeePass-Okabe.exe (the assembly inside is still named KeePass, as plugins expect).
#    Settings keep their file names, so a new build finds the settings of an older one in the same folder.
edit("KeePass/App/Configuration/AppConfigSerializer.cs",
     """						strFile = strFile.Substring(0, strFile.Length - 4);
				}
""",
     """						strFile = UrlUtil.GetFileDirectory(strFile, true, false) +
							PwDefs.ShortProductName; // Okabe: not the name of the exe
				}
""")
#    The zip brings its settings as KeePass.config.default.xml, read only while there is no KeePass.config.xml.
#    So unzipping over an older copy can't replace the user's settings.
edit("KeePass/App/Configuration/AppConfigSerializer.cs",
     """			AppConfigEx cfgGlobal = Load(g_strGlobalConfigFile, xdEnforced);
""",
     """			AppConfigEx cfgGlobal = Load(g_strGlobalConfigFile, xdEnforced);
			if((cfgGlobal == null) && !File.Exists(g_strGlobalConfigFile)) // Okabe
				cfgGlobal = Load(UrlUtil.GetFileDirectory(g_strGlobalConfigFile,
					true, false) + PwDefs.ShortProductName + ".config.default.xml", xdEnforced);
""")
edit("KeePass/App/AppDefs.cs",
     'public static readonly string Program = "KeePass.exe";',
     'public static readonly string Program = "KeePass-Okabe.exe";')
edit("KeePass/Plugins/PluginManager.cs",
     "				AppDefs.FileNames.Program, AppDefs.FileNames.XmlSerializers,\n",
     "				AppDefs.FileNames.Program, \"KeePass.exe\", AppDefs.FileNames.XmlSerializers,\n")
edit("KeePass/App/AppHelp.cs",
     """					g_strLocalHelpFile = UrlUtil.StripExtension(
						WinUtil.GetExecutable()) + ".chm";
""",
     """					g_strLocalHelpFile = UrlUtil.GetFileDirectory(
						WinUtil.GetExecutable(), true, false) + "KeePass.chm";
""")
edit("KeePass/App/Configuration/AceIntegration.cs", r'{APPDIR}\\KeePass.exe', r'{APPDIR}\\KeePass-Okabe.exe')
edit("KeePass/App/Configuration/AceIntegration.cs", '{APPDIR}/KeePass.exe', '{APPDIR}/KeePass-Okabe.exe')
#    Plugins ask .NET for "KeePass"; answer with the running program. This is upstream's own code for its test builds.
#    (KeePass-Okabe.exe.config says the same, so that an old KeePass.exe in the folder is not picked instead.)
for after in ("		private static bool g_bAsmResReg = false;\n", "			if(!g_bAsmResReg)\n",
              "			if(g_bAsmResReg)\n", "		private static Assembly AssemblyResolve("):
    edit("KeePass/Program.cs", "#if KP_DEVSNAP\n" + after, "#if true // Okabe\n" + after)
