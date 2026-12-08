# The consuming fixture supplies register, correlated_attempt, paid, cancellation_receipt and identity.
RSpec.shared_examples "a subscription" do
  it "registers a recurring checkout once without granting access" do
    attempt = correlated_attempt
    subscription = register(attempt)
    expect(subscription).to have_attributes(status: "awaiting_payment", external_id: "sub_1", current_period_end: nil)
    expect(register(attempt).id).to eq(subscription.id)
    expect(identity.provider_mappings.count).to eq(0)
  end

  it "applies paid periods, deduplicates the latest receipt, and advances on renewal" do
    subscription = register
    receipt = paid
    expect(described_class.apply(receipt: receipt, adapter: adapter)).to have_attributes(status: "active", last_transaction_id: "tran_1")
    expect(described_class.apply(receipt: receipt, adapter: adapter).id).to eq(subscription.id)
    renewal = paid(id: "evt_renewal", timestamp: 1731412718000, start: "2024-11-12T11:58:38Z", ending: "2024-12-12T11:58:38Z", transaction: "tran_2")
    expect(described_class.apply(receipt: renewal, adapter: adapter).current_period_end).to eq(Time.iso8601("2024-12-12T11:58:38Z"))
    expect { described_class.apply(receipt: receipt, adapter: adapter) }.to raise_error(described_class::LifecycleError)
  end

  it "replays a paid receipt that arrived before registration" do
    receipt = paid
    expect { described_class.apply(receipt: receipt, adapter: adapter) }.to raise_error(ActiveRecord::RecordNotFound)
    register
    expect(described_class.apply(receipt: receipt, adapter: adapter).status).to eq("active")
  end

  it "preserves the confirmed paid period on cancellation and refuses automatic reactivation" do
    subscription = register
    described_class.apply(receipt: paid, adapter: adapter)
    ending = subscription.reload.current_period_end
    cancellation = cancellation_receipt
    expect(described_class.apply(receipt: cancellation, adapter: adapter)).to have_attributes(status: "canceled", current_period_end: ending)
    expect(described_class.apply(receipt: cancellation, adapter: adapter).status).to eq("canceled")
    expect { described_class.apply(receipt: paid(id: "evt_later", timestamp: 1728734340000), adapter: adapter) }.to raise_error(described_class::LifecycleError)
  end
end
