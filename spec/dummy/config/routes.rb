Rails.application.routes.draw do
  mount Chargeable::Engine => "/billing"
end
