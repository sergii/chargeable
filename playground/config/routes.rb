Rails.application.routes.draw do
  root "playground#show"
  post "/simulate", to: "playground#simulate"
  post "/sandbox/checkout", to: "playground#checkout"
  post "/webhooks/creem", to: "sandbox_webhooks#receive"
  if Rails.env.test? && ENV["PLAYGROUND_BROWSER_ACCEPTANCE"] == "1"
    get "/__mono", to: "mono_offline#show"
    post "/__mono/checkout", to: "mono_offline#checkout"
    get "/__mono/schedule", to: "mono_offline#schedule"
    get "/__mono/history", to: "mono_offline#history"
    post "/__mono/cancel", to: "mono_offline#cancel"
    post "/__mono/webhook", to: "mono_offline_webhooks#receive"
  end
  mount Chargeable::Engine => "/billing"
end
