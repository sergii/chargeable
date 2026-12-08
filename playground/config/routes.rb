Rails.application.routes.draw do
  root "playground#show"
  post "/simulate", to: "playground#simulate"
  post "/sandbox/checkout", to: "playground#checkout"
  post "/webhooks/creem", to: "sandbox_webhooks#receive"
  mount Chargeable::Engine => "/billing"
end
