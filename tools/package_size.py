"""Record actual package bytes and largest compressed entries without altering signing."""
import pathlib, sys, zipfile, os
package, report = map(pathlib.Path, sys.argv[1:3])
with zipfile.ZipFile(package) as z:
    entries = sorted(z.infolist(), key=lambda e:e.compress_size, reverse=True)
    lines = [f"{package.name}: {package.stat().st_size/1048576:.2f} MiB ({package.stat().st_size} bytes)", "Largest compressed entries:"]
    lines += [f"{e.compress_size/1048576:8.2f} MiB  {e.filename}" for e in entries[:20]]
text = "\n".join(lines)+"\n"
report.write_text(text, encoding="utf-8")
print(text)
if os.environ.get("GITHUB_STEP_SUMMARY"):
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as f:
        f.write("\n### Package size\n\n```\n"+text+"```\n")
