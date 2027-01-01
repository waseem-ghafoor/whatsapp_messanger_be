# DELETE /:id/remove for channel account controllers. Unlike #destroy, which
# only disconnects, this deletes the account and its history for good.
module RemovesMessagingAccount
  def remove
    Messaging::RemoveAccount.call(@account)
    render_success(message: "Account removed.")
  end
end
