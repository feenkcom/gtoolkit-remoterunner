Class {
	#name : #GtRrExamplesGatingTasks,
	#superclass : #Collection,
	#instVars : [
		'items',
		'afterFirstBlock'
	],
	#category : #RemoteRunner
}

{ #category : #'instance creation' }
GtRrExamplesGatingTasks class >> withAll: aCollection afterFirst: aBlock [
	"Answer the tasks of aCollection.
	The task contexts collected from them (the job context's taskContexts) evaluate aBlock once, after the first of them has been enumerated"
	^self new setItems: aCollection afterFirst: aBlock
]

{ #category : #enumerating }
GtRrExamplesGatingTasks >> collect: aBlock [
	"Answer the collected items gated by the receiver's block"
	^GtRrExamplesGatedTaskContexts withAll: (items collect: aBlock)
		afterFirst: afterFirstBlock
]

{ #category : #enumerating }
GtRrExamplesGatingTasks >> do: aBlock [
	items do: aBlock
]

{ #category : #initialization }
GtRrExamplesGatingTasks >> setItems: aCollection afterFirst: aBlock [
	items := aCollection asArray.
	afterFirstBlock := aBlock
]

{ #category : #accessing }
GtRrExamplesGatingTasks >> size [
	^items size
]
