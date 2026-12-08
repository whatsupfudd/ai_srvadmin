{-# LANGUAGE DeriveGeneric #-}
module Wapp.Apps.AiSrvAdmin.Provision.Types where
import Data.Aeson
import Data.Int (Int32)
import Data.Text (Text)
import GHC.Generics (Generic)

data Node = Node
  { nodeKey :: Text, parentKey :: Text, nodeKind :: Text, nodeLabel :: Text
  , nodeDetail :: Text, nodeStatus :: Maybe Int32, refId :: Text
  } deriving (Eq, Show, Generic)
instance FromJSON Node
instance ToJSON Node
newtype Tree = Tree { nodes :: [Node] } deriving (Eq, Show, Generic)
instance FromJSON Tree
instance ToJSON Tree
