package e2e

import (
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"testing"

	"github.com/CNife/flyer/internal/api"
)

func TestCustomSlugLifecycle(t *testing.T) {
	s := newTestServer(t, nil)
	key := createPublisher(t, s, "publisher")
	dir := t.TempDir()
	path := writeHTML(t, dir, "report.html", "<h1>custom slug</h1>")

	out, errOut, err := runCLI(t, s.home, "", "publish", path,
		"--slug", "my-report", "--server", s.baseURL, "--key", key, "--no-qr")
	if err != nil {
		t.Fatalf("publish --slug: %v\nstderr:\n%s", err, errOut)
	}
	if got := strings.TrimSpace(out); got != s.baseURL+"/my-report" {
		t.Fatalf("stdout = %q, want %q", out, s.baseURL+"/my-report")
	}
	assertContains(t, errOut, "slug: my-report")
	status, _, body := getPage(t, s, "my-report", nil)
	assertStatus(t, status, http.StatusOK, body)
	assertContains(t, string(body), "custom slug")

	if runtime.GOOS != "windows" {
		stubDir := t.TempDir()
		name := "xdg-open"
		if runtime.GOOS == "darwin" {
			name = "open"
		}
		stub := filepath.Join(stubDir, name)
		script := "#!/bin/sh\nprintf '%s\\n' \"$1\" > \"$FLYER_OPEN_OUT\"\n"
		if err := os.WriteFile(stub, []byte(script), 0o755); err != nil {
			t.Fatalf("write browser stub: %v", err)
		}
		openOut := filepath.Join(t.TempDir(), "opened")
		env := []string{
			"FLYER_OPEN_OUT=" + openOut,
			"PATH=" + stubDir + string(os.PathListSeparator) + os.Getenv("PATH"),
		}
		if _, errOut, err := runCLIEnv(t, s.home, env, "", "open", "my-report", "--server", s.baseURL); err != nil {
			t.Fatalf("open custom slug: %v\nstderr:\n%s", err, errOut)
		}
		if got := waitForFile(t, openOut); got != s.baseURL+"/my-report" {
			t.Fatalf("browser opened %q", got)
		}
	}

	second := writeHTML(t, dir, "second.html", "<h1>second version</h1>")
	out, errOut, err = runCLI(t, s.home, "", "update", "my-report", second,
		"--server", s.baseURL, "--key", key)
	if err != nil {
		t.Fatalf("update by slug: %v\nstderr:\n%s", err, errOut)
	}
	if got := strings.TrimSpace(out); got != s.baseURL+"/my-report" {
		t.Fatalf("update stdout = %q", out)
	}
	status, _, body = getPage(t, s, "my-report", nil)
	assertStatus(t, status, http.StatusOK, body)
	assertContains(t, string(body), "second version")

	third := writeHTML(t, dir, "third.html", "<h1>third version</h1>")
	out, errOut, err = runCLI(t, s.home, "", "update", s.baseURL+"/my-report", third,
		"--server", s.baseURL, "--key", key)
	if err != nil {
		t.Fatalf("update by URL: %v\nstderr:\n%s", err, errOut)
	}
	if got := strings.TrimSpace(out); got != s.baseURL+"/my-report" {
		t.Fatalf("update by URL stdout = %q", out)
	}
	status, _, body = getPage(t, s, "my-report", nil)
	assertStatus(t, status, http.StatusOK, body)
	assertContains(t, string(body), "third version")

	_, errOut, err = runCLI(t, s.home, "", "expire", "my-report",
		"--server", s.baseURL, "--key", key)
	if err != nil {
		t.Fatalf("expire custom slug: %v\nstderr:\n%s", err, errOut)
	}
	assertContains(t, errOut, "expired my-report")
	status, _, body = getPage(t, s, "my-report", nil)
	assertStatus(t, status, http.StatusGone, body)

	_, errOut, err = runCLI(t, s.home, "", "delete", "my-report",
		"--server", s.baseURL, "--key", key)
	if err != nil {
		t.Fatalf("delete custom slug: %v\nstderr:\n%s", err, errOut)
	}
	assertContains(t, errOut, "deleted my-report")
	status, _, body = getPage(t, s, "my-report", nil)
	assertStatus(t, status, http.StatusNotFound, body)
}

func TestCustomSlugPassword(t *testing.T) {
	s := newTestServer(t, nil)
	key := createPublisher(t, s, "publisher")
	path := writeHTML(t, t.TempDir(), "secret.html", "<h1>secret custom</h1>")

	resp := publishPage(t, s, key, path, "--slug", "secret-link", "--password", "correct horse")
	if resp.Slug != "secret-link" || resp.URL != s.baseURL+"/secret-link" || !resp.Protected {
		t.Fatalf("publish response = %+v", resp)
	}
	status, _, body := getPage(t, s, "secret-link", nil)
	assertStatus(t, status, http.StatusUnauthorized, body)
	jar := newCookieJar(t)
	status, body = postPassword(t, s, "secret-link", "wrong", jar)
	assertStatus(t, status, http.StatusUnauthorized, body)
	status, body = postPassword(t, s, "secret-link", "correct horse", jar)
	assertStatus(t, status, http.StatusOK, body)
	assertContains(t, string(body), "secret custom")
	status, _, body = getPage(t, s, "secret-link", jar)
	assertStatus(t, status, http.StatusOK, body)
	assertContains(t, string(body), "secret custom")
}

func TestCustomSlugValidation(t *testing.T) {
	s := newTestServer(t, nil)
	key := createPublisher(t, s, "publisher")
	path := writeHTML(t, t.TempDir(), "valid.html", "<h1>valid</h1>")

	invalid := []string{
		"ab",
		strings.Repeat("a", 65),
		"has space",
		"-abc",
		"abc-",
		"_abc",
		"abc_",
		"a.b",
		"team/report",
	}
	for _, slug := range invalid {
		_, errOut, err := runCLI(t, s.home, "", "publish", path,
			"--slug", slug, "--server", s.baseURL, "--key", key, "--no-qr")
		if err == nil {
			t.Errorf("CLI accepted invalid slug %q", slug)
			continue
		}
		assertContains(t, errOut, "invalid slug")

		status, _, body := apiRequest(t, s, http.MethodPost, "/api/pages", key,
			api.PublishRequest{HTML: "<h1>x</h1>", Slug: slug})
		assertStatus(t, status, http.StatusBadRequest, body)
		assertContains(t, string(body), "invalid slug")
	}

	for _, slug := range []string{"health", "API", "Admin"} {
		_, errOut, err := runCLI(t, s.home, "", "publish", path,
			"--slug", slug, "--server", s.baseURL, "--key", key, "--no-qr")
		if err == nil {
			t.Errorf("CLI accepted reserved slug %q", slug)
			continue
		}
		assertContains(t, errOut, "slug is reserved")

		status, _, body := apiRequest(t, s, http.MethodPost, "/api/pages", key,
			api.PublishRequest{HTML: "<h1>x</h1>", Slug: slug})
		assertStatus(t, status, http.StatusBadRequest, body)
		assertContains(t, string(body), "slug is reserved")
	}

	status, _, body := apiRequest(t, s, http.MethodGet, "/health", "", nil)
	assertStatus(t, status, http.StatusOK, body)
	assertContains(t, string(body), "ok")

	out, errOut, err := runCLI(t, s.home, "", "list", "--server", s.baseURL, "--key", key, "--json")
	if err != nil {
		t.Fatalf("list: %v\nstderr:\n%s", err, errOut)
	}
	var list api.PageListResponse
	if err := json.Unmarshal([]byte(out), &list); err != nil {
		t.Fatalf("decode list: %v\n%s", err, out)
	}
	if list.Total != 0 {
		t.Fatalf("invalid publishes created pages: %+v", list.Pages)
	}
}

func TestCustomSlugConflict(t *testing.T) {
	s := newTestServer(t, nil)
	key1 := createPublisher(t, s, "one")
	key2 := createPublisher(t, s, "two")
	path := writeHTML(t, t.TempDir(), "first.html", "<h1>first owner</h1>")

	resp := publishPage(t, s, key1, path, "--slug", "taken", "--title", "Original")
	if resp.Slug != "taken" {
		t.Fatalf("publish response = %+v", resp)
	}

	second := writeHTML(t, t.TempDir(), "second.html", "<h1>second owner</h1>")
	_, errOut, err := runCLI(t, s.home, "", "publish", second,
		"--slug", "taken", "--server", s.baseURL, "--key", key2, "--json")
	if err == nil || !strings.Contains(errOut, "slug already exists") {
		t.Fatalf("CLI conflict error = %v, stderr = %q", err, errOut)
	}

	for _, key := range []string{key1, key2} {
		status, _, body := apiRequest(t, s, http.MethodPost, "/api/pages", key,
			api.PublishRequest{HTML: "<h1>replacement</h1>", Slug: "taken"})
		assertStatus(t, status, http.StatusConflict, body)
		assertContains(t, string(body), "slug already exists")
	}

	status, _, body := getPage(t, s, "taken", nil)
	assertStatus(t, status, http.StatusOK, body)
	assertContains(t, string(body), "first owner")
	page := listPage(t, s, key1, "taken")
	if page.Title != "Original" {
		t.Fatalf("original title changed: %+v", page)
	}
	status, _, body = apiRequest(t, s, http.MethodGet, "/api/pages", key1, nil)
	assertStatus(t, status, http.StatusOK, body)
	var list api.PageListResponse
	if err := json.Unmarshal(body, &list); err != nil {
		t.Fatalf("decode list: %v\n%s", err, body)
	}
	if list.Total != 1 {
		t.Fatalf("conflicting publishes created pages: %+v", list.Pages)
	}
}

func TestCustomSlugReuseWithinGrace(t *testing.T) {
	s := newTestServer(t, nil)
	key1 := createPublisher(t, s, "one")
	key2 := createPublisher(t, s, "two")
	dir := t.TempDir()
	first := writeHTML(t, dir, "first.html", "<h1>old owner content</h1>")

	publishPage(t, s, key1, first, "--slug", "reuse-own", "--permanent", "--password", "oldpass", "--title", "Old")
	if _, errOut, err := runCLI(t, s.home, "", "expire", "reuse-own",
		"--server", s.baseURL, "--key", key1); err != nil {
		t.Fatalf("expire: %v\nstderr:\n%s", err, errOut)
	}
	status, _, body := getPage(t, s, "reuse-own", nil)
	assertStatus(t, status, http.StatusGone, body)

	second := writeHTML(t, dir, "second.html", "<h1>other key</h1>")
	_, errOut, err := runCLI(t, s.home, "", "publish", second,
		"--slug", "reuse-own", "--server", s.baseURL, "--key", key2, "--json")
	if err == nil || !strings.Contains(errOut, "slug already exists") {
		t.Fatalf("other key reuse error = %v, stderr = %q", err, errOut)
	}

	third := writeHTML(t, dir, "third.html", "<h1>owner reclaimed</h1>")
	resp := publishPage(t, s, key1, third, "--slug", "reuse-own", "--title", "New")
	if resp.Slug != "reuse-own" || resp.Protected {
		t.Fatalf("owner reclaim response = %+v", resp)
	}
	status, _, body = getPage(t, s, "reuse-own", nil)
	assertStatus(t, status, http.StatusOK, body)
	assertContains(t, string(body), "owner reclaimed")
	if page := listPage(t, s, key1, "reuse-own"); page.Title != "New" {
		t.Fatalf("reclaim did not reset title: %+v", page)
	}

	adminFirst := writeHTML(t, dir, "admin1.html", "<h1>admin old</h1>")
	publishPage(t, s, key2, adminFirst, "--slug", "reuse-admin", "--permanent", "--title", "Old Admin")
	if _, errOut, err := runCLI(t, s.home, "", "expire", "reuse-admin",
		"--server", s.baseURL, "--key", key2); err != nil {
		t.Fatalf("expire admin target: %v\nstderr:\n%s", err, errOut)
	}
	adminNext := writeHTML(t, dir, "admin2.html", "<h1>admin reclaimed</h1>")
	out, errOut, err := runCLI(t, s.home, "", "publish", adminNext,
		"--slug", "reuse-admin", "--title", "Admin New",
		"--server", s.baseURL, "--key", s.adminKey, "--json")
	if err != nil {
		t.Fatalf("admin reclaim: %v\nstderr:\n%s", err, errOut)
	}
	var adminResp api.PublishResponse
	if err := json.Unmarshal([]byte(out), &adminResp); err != nil {
		t.Fatalf("decode admin reclaim: %v\n%s", err, out)
	}
	if adminResp.Slug != "reuse-admin" {
		t.Fatalf("admin reclaim response = %+v", adminResp)
	}
	status, _, body = getPage(t, s, "reuse-admin", nil)
	assertStatus(t, status, http.StatusOK, body)
	assertContains(t, string(body), "admin reclaimed")
}

func TestDefaultSlugRemainsRandom(t *testing.T) {
	s := newTestServer(t, nil)
	key := createPublisher(t, s, "publisher")
	shape := regexp.MustCompile(`^[A-Za-z0-9]{8}$`)
	resp := publishAPI(t, s, key, api.PublishRequest{HTML: "<h1>random</h1>"})
	if !shape.MatchString(resp.Slug) {
		t.Fatalf("default slug = %q, want 8 base62 chars", resp.Slug)
	}
	if resp.URL != s.baseURL+"/"+resp.Slug {
		t.Fatalf("default URL = %q", resp.URL)
	}
}
