module Chargeable
  module Webhooks
    Event = Data.define(:id, :type, :occurred_at, :external_object_id, :data, :digest)
  end
end
