Rails.application.routes.draw do
  root "playground#show"
  post "/simulate", to: "playground#simulate"
  mount Chargeable::Engine => "/billing"
end
