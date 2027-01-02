// 覆盖 ProjectPodRow 外部链接过滤、英雄卡与次级行全交互及边界状态测试。
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { ProjectPodRow, resolvePrimaryExternalLink } from "@widgets/schema/ProjectPodRow";
import { SCHEMA_WIDGET_CONSTANTS as C } from "@widgets/schema/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { makeTestProject } from "./covTestFixtures";

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("ProjectPodRow 外部链接解析、英雄/次级形态与全部交互测试", () => {
  it("resolvePrimaryExternalLink 过滤非网页协议、非法 URL 与本机回环地址并去除 www 前缀", () => {
    expect(
      resolvePrimaryExternalLink([
        "not-a-url",
        "file:///etc/hosts",
        "http://localhost:3000",
        "http://127.0.0.1:8080",
        "http://dev.localhost:5173",
        "https://www.linear.app/team",
      ]),
    ).toEqual({ url: "https://www.linear.app/team", domain: "linear.app" });

    expect(resolvePrimaryExternalLink(["https://docs.rs/tokio"])).toEqual({
      url: "https://docs.rs/tokio",
      domain: "docs.rs",
    });
    expect(resolvePrimaryExternalLink(["http://0.0.0.0:9000"])).toBeNull();
  });

  it("覆盖英雄卡与次级行、缺省分支/无端口/无外链/干净仓库、单双击及编辑态拦截", () => {
    const onEditor = vi.fn();
    const onFinder = vi.fn();
    const onITerm = vi.fn();
    const onChrome = vi.fn();

    const { rerender } = render(
      <ul>
        <ProjectPodRow
          project={makeTestProject()}
          isHero={true}
          showGitDiff={true}
          showPorts={true}
          showITermBadge={true}
          isEditing={false}
          onOpenEditor={onEditor}
          onOpenFinder={onFinder}
          onOpenITerm={onITerm}
          onOpenChrome={onChrome}
        />
      </ul>,
    );

    expect(screen.getByText("+3")).toBeTruthy();
    expect(screen.getByText("↑2")).toBeTruthy();
    expect(document.querySelector(".sd-iterm-active-dot")).not.toBeNull();
    expect(screen.queryByText(":8080")).toBeNull();

    const folderBtn = screen.getByRole("button", {
      name: `${C.ACTION_OPEN_FOLDER_ARIA} SmartDesktop`,
    });
    fireEvent.doubleClick(folderBtn);
    fireEvent.click(folderBtn);
    expect(onFinder).toHaveBeenCalledWith("/Users/dev/SmartDesktop");

    const portBtn = screen.getByRole("button", {
      name: `${C.ACTION_OPEN_PORT_ARIA} SmartDesktop :3000`,
    });
    fireEvent.doubleClick(portBtn);
    fireEvent.click(portBtn);
    expect(onChrome).toHaveBeenCalledWith("http://localhost:3000");

    const webBtn = screen.getByRole("button", {
      name: `${C.ACTION_OPEN_LINKED_WEB_ARIA} SmartDesktop github.com`,
    });
    fireEvent.doubleClick(webBtn);
    fireEvent.click(webBtn);
    expect(onChrome).toHaveBeenCalledWith("https://www.github.com/acme/repo");

    const editorBtn = screen.getByRole("button", {
      name: `${C.ACTION_EDITOR_ARIA} SmartDesktop`,
    });
    fireEvent.doubleClick(editorBtn);
    fireEvent.click(editorBtn);
    expect(onEditor).toHaveBeenCalledTimes(1);

    const itermBtn = screen.getByRole("button", {
      name: `${C.ACTION_ITERM_LABEL} SmartDesktop`,
    });
    fireEvent.doubleClick(itermBtn);
    fireEvent.click(itermBtn);
    expect(onITerm).toHaveBeenCalledWith("/Users/dev/SmartDesktop");

    const row = document.querySelector<HTMLElement>('[data-project-id="proj-1"]');
    if (row !== null) {
      fireEvent.doubleClick(row);
    }
    expect(onEditor).toHaveBeenCalledTimes(2);

    rerender(
      <ul>
        <ProjectPodRow
          project={makeTestProject({
            gitBranch: null,
            dirtyCount: 0,
            aheadCount: 0,
            activePorts: [],
            linkedUrls: [],
            hasITermSession: false,
            heatScore: 0.01,
          })}
          isHero={false}
          showGitDiff={false}
          showPorts={false}
          showITermBadge={false}
          isEditing={true}
          onOpenEditor={onEditor}
          onOpenFinder={onFinder}
          onOpenITerm={onITerm}
          onOpenChrome={onChrome}
        />
      </ul>,
    );
    expect(screen.getByText(C.NO_BRANCH_FALLBACK)).toBeTruthy();
    expect(document.querySelector(".sd-iterm-active-dot")).toBeNull();
    const compactRow = document.querySelector<HTMLElement>('[data-project-id="proj-1"]');
    if (compactRow !== null) {
      fireEvent.doubleClick(compactRow);
    }
    expect(onEditor).toHaveBeenCalledTimes(2);
  });
});
