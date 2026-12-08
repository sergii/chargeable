require "rails_helper"
require "chargeable-mono"

RSpec.describe Chargeable::Payments do
  let!(:identity) { Chargeable::Customers::Identity.create!(reference: "account") }
  let!(:product) { Chargeable::Catalog::Product.create!(key: "pro", name: "Pro") }
  let!(:price) { product.prices.create!(key: "once", currency: "UAH", amount_minor: 4200) }
  let(:key) { OpenSSL::PKey::EC.generate("prime256v1") }
  let(:client) { instance_double(Chargeable::Mono::Client, mode: :test) }
  let(:adapter) { Chargeable::Mono::Adapter.new(client: client, account_key: "merchant", webhook_public_key: Base64.strict_encode64(key.public_to_pem)) }
  let(:snapshot) do
    { "invoiceId" => "invoice_1", "reference" => "req_1", "status" => "success",
      "amount" => 4200, "finalAmount" => 4200, "ccy" => 980, "modifiedDate" => "2026-12-08T12:00:01Z" }
  end
  let!(:attempt) do
    allow(client).to receive(:create_invoice).with(amount_minor: 4200, currency: "UAH", reference: "req_1")
      .and_return("invoiceId" => "invoice_1", "pageUrl" => "https://pay.mbnk.biz/invoice_1")
    Chargeable::Checkout.create(customer_reference: identity.reference, price_key: price.key, adapter: adapter, request_id: "req_1")
    Chargeable::Checkout::Attempt.find_by!(request_id: "req_1")
  end

  after do
    Chargeable::Payments::Payment.delete_all
    Chargeable::Checkout::Attempt.delete_all
    Chargeable::Webhooks::Receipt.delete_all
    Chargeable::Customers::ProviderMapping.delete_all
    Chargeable::Customers::Identity.delete_all
    Chargeable::Catalog::ProviderMapping.delete_all
    Chargeable::Catalog::Price.delete_all
    Chargeable::Catalog::Product.delete_all
  end

  def notice(data = snapshot, using: adapter)
    body = JSON.generate(data)
    Chargeable::Webhooks.receive(adapter: using, raw_body: body, signature: Base64.strict_encode64(key.sign("SHA256", body)))
  end

  def reconcile(data = snapshot, receipt: nil)
    allow(client).to receive(:invoice_status).with(invoice_id: "invoice_1").and_return(data)
    described_class.reconcile(attempt: attempt, adapter: adapter, receipt: receipt)
  end

  it "requires the authenticated read to confirm a signed notice and persists only one payment" do
    receipt = notice
    expect(Chargeable::Payments::Payment.count).to eq(0)
    expect(reconcile(receipt: receipt)).to have_attributes(status: "paid", provider_status: "success", final_amount_minor: 4200)
    expect(reconcile(receipt: receipt).id).to eq(attempt.reload.payment.id)
    expect(Chargeable::Payments::Payment.count).to eq(1)
    expect(attempt.status).to eq(:pending)
  end

  it "can poll without a webhook, including expiration" do
    expect(reconcile(snapshot.merge("status" => "created", "finalAmount" => 0))).to have_attributes(status: "pending")
    expect(reconcile(snapshot.merge("status" => "expired", "modifiedDate" => "2026-12-08T12:00:02Z"))).to have_attributes(status: "failed")
  end

  it "does not accept mismatched invoice, reference, original amount or currency" do
    [{ "invoiceId" => "other" }, { "reference" => "other" }, { "amount" => 4300 }, { "ccy" => 840 }].each do |change|
      expect { reconcile(snapshot.merge(change)) }.to raise_error(described_class::ReconciliationError)
    end
    expect(Chargeable::Payments::Payment.count).to eq(0)
  end

  it "rejects a provider read behind or conflicting with a signed notice" do
    receipt = notice
    expect { reconcile(snapshot.merge("modifiedDate" => "2026-12-08T12:00:00Z"), receipt: receipt) }.to raise_error(described_class::ReconciliationError)
    expect { reconcile(snapshot.merge("status" => "processing"), receipt: receipt) }.to raise_error(described_class::ReconciliationError)
    expect(Chargeable::Payments::Payment.count).to eq(0)
  end

  it "does not let old snapshots overwrite a newer payment" do
    paid = reconcile
    expect { reconcile(snapshot.merge("status" => "processing", "modifiedDate" => "2026-12-08T12:00:00Z")) }.to raise_error(described_class::ReconciliationError)
    expect(paid.reload.status).to eq("paid")
  end

  it "marks partial amounts or a cancellation as requiring review and never automatically restores paid" do
    paid = reconcile
    canceled = snapshot.merge("cancelList" => [{ "status" => "processing", "amount" => 100 }])
    expect(reconcile(canceled)).to have_attributes(id: paid.id, status: "review_required")
    expect(reconcile(snapshot.merge("modifiedDate" => "2026-12-08T12:00:02Z"))).to have_attributes(status: "review_required")
  end

  it "requires review when a signed notice includes cancellation evidence even if the read omits it" do
    receipt = notice(snapshot.merge("cancelList" => [{ "status" => "processing", "amount" => 100 }]))
    expect(reconcile(receipt: receipt)).to have_attributes(status: "review_required")
  end

  it "does not grant paid status for a mismatching final amount" do
    expect(reconcile(snapshot.merge("finalAmount" => 4100))).to have_attributes(status: "review_required")
  end

  it "rejects cross-account receipts and unresolved attempts before HTTP" do
    other = Chargeable::Mono::Adapter.new(client: client, account_key: "other", webhook_public_key: Base64.strict_encode64(key.public_to_pem))
    receipt = notice(using: other)
    expect(client).not_to receive(:invoice_status)
    expect { described_class.reconcile(attempt: attempt, adapter: adapter, receipt: receipt) }.to raise_error(described_class::ReconciliationError)
    attempt.update!(external_checkout_id: nil)
    expect { described_class.reconcile(attempt: attempt, adapter: adapter) }.to raise_error(described_class::ReconciliationError)
  end

  it "rejects calls inside an open transaction" do
    expect(client).not_to receive(:invoice_status)
    ActiveRecord::Base.transaction do
      expect { described_class.reconcile(attempt: attempt, adapter: adapter) }.to raise_error(described_class::ReconciliationError)
    end
  end
end
