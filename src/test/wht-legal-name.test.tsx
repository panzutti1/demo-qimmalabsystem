import { beforeEach, describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import type { ReactNode } from "react";

const rpc = vi.hoisted(() => vi.fn());
vi.mock("@/integrations/supabase/client", () => ({ supabase: { rpc } }));
vi.mock("@/features/company/api", async (load) => {
  const m = await load<typeof import("@/features/company/api")>();
  return { ...m, useCompany: () => m.DEFAULT_COMPANY };
});
vi.mock("@/features/documents/PaperPreviewDialog", () => ({
  PaperPreviewDialog: (p: { subtitle: ReactNode; children: ReactNode }) => (
    <div>
      {p.subtitle}
      <main>{p.children}</main>
    </div>
  ),
}));

import { WhtNoticeDialog } from "@/features/wht/WhtNoticeDialog";
import type { NoticePaperData } from "@/features/wht/model";

const d = {
  partyId: "p1",
  no: "2026/0005",
  supplier: "ستيلا سى كلوب",
  supplierTaxId: "204/942/373",
  amount: 170,
  gross: 6460,
  base: 5666.67,
  rate: 3,
  date: "2026-12-27",
  about: "",
  entries: [],
  preliminary: false,
  void: false,
} as unknown as NoticePaperData;

const show = (x: NoticePaperData) =>
  render(
    <QueryClientProvider client={new QueryClient()}>
      <WhtNoticeDialog d={x} onClose={() => {}} />
    </QueryClientProvider>,
  );

describe("supplier's legal name on «إشعار خصم» (owner 2026-12-30)", () => {
  beforeEach(() => rpc.mockReset());
  it("saves the typed name and prints it on the paper", async () => {
    rpc.mockResolvedValue({
      data: { legal_name: "شركة ستيلا دي ماري", saved_on_supplier: true, notices: 1 },
      error: null,
    });
    show(d);
    fireEvent.click(screen.getByRole("button", { name: "الاسم القانوني في الإشعار" }));
    const save = screen.getByRole("button", { name: "سجّله" });
    expect(save).toHaveProperty("disabled", true);
    fireEvent.change(screen.getByLabelText("الاسم القانوني للمورد"), {
      target: { value: " شركة ستيلا دي ماري " },
    });
    fireEvent.click(save);
    await waitFor(() =>
      expect(screen.getByRole("main").textContent).toContain("شركة / شركة ستيلا دي ماري"),
    );
    expect(rpc).toHaveBeenCalledWith("wht_supplier_legal_name_save", {
      _party: "p1",
      _name: "شركة ستيلا دي ماري",
    });
    expect(screen.queryByLabelText("الاسم القانوني للمورد")).toBeNull();
  });
  it("keeps the old name when saving is refused", async () => {
    rpc.mockResolvedValue({ data: null, error: { message: "ليس لديك صلاحية" } });
    show(d);
    fireEvent.click(screen.getByRole("button", { name: "الاسم القانوني في الإشعار" }));
    fireEvent.change(screen.getByLabelText("الاسم القانوني للمورد"), {
      target: { value: "اسم تاني" },
    });
    fireEvent.click(screen.getByRole("button", { name: "سجّله" }));
    await waitFor(() => expect(rpc).toHaveBeenCalled());
    expect(screen.getByRole("main").textContent).toContain("ستيلا سى كلوب");
  });
  it("is not offered on a void notice", () => {
    show({ ...d, void: true } as NoticePaperData);
    expect(screen.queryByRole("button", { name: "الاسم القانوني في الإشعار" })).toBeNull();
  });
});
