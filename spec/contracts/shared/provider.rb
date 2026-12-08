RSpec.shared_examples "a provider" do |expected_capabilities|
  it "advertises exactly the supported capabilities" do
    expect(subject).to be_a(Chargeable::Provider)
    expect(subject.capabilities).to match_array(expected_capabilities)
    expect(subject.capabilities).to be_frozen
    expect(subject.supports?(:nonexistent)).to be(false)
    expected_capabilities.each { |capability| expect(subject.supports?(capability)).to be(true) }
  end

  operations = {
    checkout: { create_checkout: { customer_reference: "account", price_reference: "monthly" } },
    hosted_checkout: { create_hosted_checkout: { customer_reference: "account", price_reference: "monthly", external_kind: "product", external_id: "prod", request_id: "req" } },
    amount_hosted_checkout: { create_amount_checkout: { customer_reference: "account", price_reference: "monthly", amount_minor: 1000, currency: "UAH", request_id: "req" } },
    amount_recurring_checkout: { create_recurring_checkout: { customer_reference: "account", price_reference: "monthly", amount_minor: 1000, currency: "UAH", billing_interval: "month", interval_count: 1, request_id: "req" } },
    subscription_schedule_read: { subscription_schedule: { external_checkout_id: "s2_example" } },
    subscription_charge_history: { subscription_charge_history: { external_checkout_id: "s2_example", date_from: Time.utc(2026, 12, 1) } },
    subscription_schedule_cancel: { cancel_subscription_schedule: { external_checkout_id: "s2_example" } },
    payment_confirmation: { payment_snapshot: { external_checkout_id: "invoice_1" }, payment_notice: { receipt: nil } },
    webhook_verification: { verify_webhook: { raw_body: "{}", signature: "a" * 64 } },
    checkout_correlation: { checkout_completion: { receipt: nil } },
    subscription_lifecycle: { subscription_origin: { receipt: nil }, subscription_change: { receipt: nil } }
  }

  operations.each do |capability, methods|
    next if expected_capabilities.include?(capability)

    methods.each do |operation, arguments|
      it "rejects unsupported #{operation}" do
        expect(subject.supports?(capability)).to be(false)
        expect { subject.public_send(operation, **arguments) }.to raise_error(Chargeable::UnsupportedCapabilityError)
      end
    end
  end
end

RSpec.shared_examples "a simulated checkout provider" do
  it "returns a simulated session with its original references" do
    expect(subject.supports?(:checkout)).to be(true)
    result = subject.create_checkout(customer_reference: "account", price_reference: "monthly")
    expect(result).to be_a(Chargeable::Checkout::Session)
    expect(result).to have_attributes(simulated: true, customer_reference: "account", price_reference: "monthly")
    expect(result.id).not_to be_empty
  end

  it "rejects blank references" do
    expect { subject.create_checkout(customer_reference: "", price_reference: "monthly") }.to raise_error(ArgumentError)
    expect { subject.create_checkout(customer_reference: "account", price_reference: "") }.to raise_error(ArgumentError)
  end
end

RSpec.shared_examples "a hosted checkout provider" do
  it "returns a pending normalized session, preserving the requested scope and references" do
    expect(subject.supports?(:hosted_checkout)).to be(true)
    result = subject.create_hosted_checkout(**hosted_arguments)
    expect(result).to be_a(Chargeable::Checkout::HostedSession)
    expect(result).to have_attributes(
      id: expected_checkout_id, url: expected_checkout_url, status: :pending, simulated: false,
      provider: subject.provider_key, mode: subject.mode, account_key: subject.account_key,
      customer_reference: hosted_arguments.fetch(:customer_reference),
      price_reference: hosted_arguments.fetch(:price_reference), request_id: hosted_arguments.fetch(:request_id)
    )
    expect(URI.parse(result.url)).to be_a(URI::HTTPS)
  end
end

RSpec.shared_examples "a webhook verification provider" do
  it "normalizes an authenticated event" do
    expect(subject.supports?(:webhook_verification)).to be(true)
    event = subject.verify_webhook(raw_body: signed_body, signature: valid_signature)
    expect(event).to be_a(Chargeable::Webhooks::Event)
    expect(event).to have_attributes(id: expected_event_id, type: expected_event_type, external_object_id: expected_object_id)
    expect(event.digest).to eq(Digest::SHA256.hexdigest(signed_body))
    expect(event.occurred_at).to be_a(Time)
  end

  it "rejects an invalid signature and a modified body" do
    expect { subject.verify_webhook(raw_body: signed_body, signature: invalid_signature) }.to raise_error(signature_error)
    expect { subject.verify_webhook(raw_body: signed_body + " ", signature: valid_signature) }.to raise_error(signature_error)
  end
end

RSpec.shared_examples "a subscription lifecycle provider" do
  it "normalizes a recurring subscription origin" do
    expect(subject.supports?(:subscription_lifecycle)).to be(true)
    expect(subject.subscription_origin(receipt: recurring_receipt)).to eq(expected_origin)
  end

  it "normalizes a paid period" do
    expect(subject.subscription_change(receipt: paid_receipt)).to eq(expected_paid_change)
  end

  it "normalizes cancellation" do
    expect(subject.subscription_change(receipt: canceled_receipt)).to eq(expected_canceled_change)
  end

  it "rejects an unsupported event" do
    expect { subject.subscription_change(receipt: recurring_receipt) }.to raise_error(Chargeable::Subscriptions::LifecycleError)
  end
end

RSpec.shared_examples "a checkout correlation provider" do
  it "normalizes a verified checkout completion" do
    expect(subject.supports?(:checkout_correlation)).to be(true)
    expect(subject.checkout_completion(receipt: recurring_receipt)).to eq(expected_completion)
  end

  it "rejects a non-checkout event" do
    expect { subject.checkout_completion(receipt: paid_receipt) }.to raise_error(Chargeable::Checkout::CorrelationError)
  end
end

RSpec.shared_examples "an amount-based hosted checkout provider" do
  it "normalizes a pending hosted checkout using a local price and no external product" do
    expect(subject.supports?(:amount_hosted_checkout)).to be(true)
    result = subject.create_amount_checkout(**amount_arguments)
    expect(result).to be_a(Chargeable::Checkout::HostedSession)
    expect(result).to have_attributes(id: expected_checkout_id, url: expected_checkout_url,
      provider: subject.provider_key, mode: subject.mode, account_key: subject.account_key,
      request_id: amount_arguments.fetch(:request_id), customer_reference: amount_arguments.fetch(:customer_reference),
      price_reference: amount_arguments.fetch(:price_reference), status: :pending, simulated: false)
    expect(URI.parse(result.url)).to be_a(URI::HTTPS)
  end
end

RSpec.shared_examples "a payment confirmation provider" do
  it "normalizes the authenticated provider read" do
    expect(subject.supports?(:payment_confirmation)).to be(true)
    expect(subject.payment_snapshot(external_checkout_id: expected_checkout_id)).to eq(expected_payment_snapshot)
  end

  it "normalizes a persisted invoice notice separately from the authenticated read" do
    expect(subject.payment_notice(receipt: payment_receipt)).to eq(expected_payment_snapshot)
  end
end
